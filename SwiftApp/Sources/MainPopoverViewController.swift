import Cocoa
import QuartzCore

class MainPopoverViewController: NSViewController {
    
    weak var appDelegate: AppDelegate?
    
    private let scrollView = NSScrollView()
    private let tableView = NSTableView()
    private let clipView = FlippedClipView()
    
    // Data Source
    private var tableRepos: [RepoDisplayData] = []
    private var lastRowHeight: CGFloat = 40
    
    // Contenedores fijos para Header y Footer
    private let headerContainer = NSView()
    private let footerContainer = NSView()
    
    private var headerView: HeaderMenuItemView?
    private var footerView: FooterMenuItemView?
    
    private var headerHeightConstraint: NSLayoutConstraint?
    private var footerHeightConstraint: NSLayoutConstraint?
    private var nrvMaxHeightConstraint: NSLayoutConstraint?
    
    private var isRebuildingMenu = false
    
    // Centralized Mouse Tracking
    private var mouseMonitor: Any?
    private var rightClickMonitor: Any?
    internal var currentlyHighlightedRow: RepoMenuItemView?
    internal var currentlyHighlightedRowIndex: Int?
    private var lastMousePosition: NSPoint = .zero
    
    private var sheenMinuteTimer: Timer?
    
    // Pre-calculated search index for instant filtering in large repository libraries (900+ repos)
    private struct SearchIndexEntry {
        let repo: RepoConfig
        let lowerName: String
        let lowerLastName: String
        let lowerTags: [String]
    }
    private var searchIndex: [SearchIndexEntry] = []
    private var searchIndexReposRef: [RepoConfig]?
    
    private func getSearchIndex(for repos: [RepoConfig]) -> [SearchIndexEntry] {
        if let cached = searchIndexReposRef, cached == repos {
            return searchIndex
        }
        let index = repos.map { repo in
            SearchIndexEntry(
                repo: repo,
                lowerName: repo.name.lowercased(),
                lowerLastName: repo.name.split(separator: "/").last?.lowercased() ?? "",
                lowerTags: repo.tags?.map { $0.lowercased() } ?? []
            )
        }
        searchIndex = index
        searchIndexReposRef = repos
        return index
    }
    
    init(appDelegate: AppDelegate) {
        self.appDelegate = appDelegate
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func loadView() {
        let container = MainPopoverView()
        container.appDelegate = self.appDelegate
        self.view = container
        
        // 1. Setup Table & ScrollView
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        
        clipView.postsBoundsChangedNotifications = true
        scrollView.contentView = clipView
        
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.headerView = nil
        tableView.backgroundColor = .clear
        tableView.selectionHighlightStyle = .none
        tableView.intercellSpacing = NSSize.zero
        if #available(macOS 11.0, *) {
            tableView.style = .plain
        }
        
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("RepoColumn"))
        tableView.addTableColumn(column)
        tableView.dataSource = self
        tableView.delegate = self
        
        scrollView.documentView = tableView
        
        // 3. Setup NoSearchResultsView (init early to include in stack)
        let nrv = NoSearchResultsView()
        nrv.translatesAutoresizingMaskIntoConstraints = false
        nrv.isHidden = true
        self.noSearchResultsView = nrv
        nrv.onTagSelected = { [weak appDelegate] tag in
            guard let appDelegate = appDelegate else { return }
            appDelegate.currentSearchQuery = tag
            appDelegate.searchField?.stringValue = tag
            appDelegate.filterMenuBySearchQuery(tag)
            appDelegate.headerView?.updateSearchOpacity()
        }
        
        // 4. Use a Master StackView to guarantee zero gaps
        let masterStack = NSStackView(views: [headerContainer, nrv, scrollView, footerContainer])
        masterStack.translatesAutoresizingMaskIntoConstraints = false
        masterStack.orientation = .vertical
        masterStack.spacing = 0
        masterStack.alignment = .centerX
        masterStack.distribution = .fill
        
        container.addSubview(masterStack)
        
        NSLayoutConstraint.activate([
            masterStack.topAnchor.constraint(equalTo: container.topAnchor),
            masterStack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            masterStack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            masterStack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            
            headerContainer.widthAnchor.constraint(equalTo: masterStack.widthAnchor),
            footerContainer.widthAnchor.constraint(equalTo: masterStack.widthAnchor),
            scrollView.widthAnchor.constraint(equalTo: masterStack.widthAnchor),
            
            tableView.topAnchor.constraint(equalTo: clipView.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: clipView.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: clipView.trailingAnchor)
        ])
        
        headerContainer.translatesAutoresizingMaskIntoConstraints = false
        footerContainer.translatesAutoresizingMaskIntoConstraints = false
        
        headerHeightConstraint = headerContainer.heightAnchor.constraint(equalToConstant: Constants.menuHeaderFooterHeight)
        headerHeightConstraint?.isActive = true
        
        footerHeightConstraint = footerContainer.heightAnchor.constraint(equalToConstant: Constants.menuHeaderFooterHeight)
        footerHeightConstraint?.isActive = true
        
        nrvMaxHeightConstraint = nrv.heightAnchor.constraint(lessThanOrEqualToConstant: Constants.menuMaxHeight)
        nrvMaxHeightConstraint?.isActive = true
        
        setupScrollObservation()
    }
    
    private func setupScrollObservation() {
        NotificationCenter.default.addObserver(self, selector: #selector(handleScroll), name: NSView.boundsDidChangeNotification, object: clipView)
    }
    
    @objc private func handleScroll() {
        updateHighlightUnderMouse()
        closeReleaseNotesIfScrolledOutOfView()
    }
    
    private func closeReleaseNotesIfScrolledOutOfView() {
        guard !isRebuildingMenu,
              let appDelegate = appDelegate,
              let popover = appDelegate.releaseNotesPopover,
              popover.isShown,
              let vc = popover.contentViewController as? ReleaseNotesViewController,
              let currentRepo = vc.currentRepoName else {
            return
        }
        
        guard let rowIndex = tableRepos.firstIndex(where: { $0.repoName == currentRepo }) else {
            popover.close()
            URLCache.shared.removeAllCachedResponses()
            return
        }
        
        let rowRect = tableView.rect(ofRow: rowIndex)
        let visibleRect = clipView.documentVisibleRect
        let intersection = visibleRect.intersection(rowRect)
        
        // If the anchor row has scrolled out of the visible viewport (less than 4pt visible at boundary)
        if intersection.isNull || intersection.isEmpty || intersection.height < 4 {
            popover.close()
            URLCache.shared.removeAllCachedResponses()
        }
    }
    
    override func viewWillAppear() {
        super.viewWillAppear()
        // Universal mouse tracking: catches movement even when over subviews (buttons)
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            self?.updateHighlightUnderMouse()
            return event
        }
        
        // Suppress right-click context menu specifically on search field
        rightClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown]) { [weak self] event in
            guard let self = self, let searchField = self.headerView?.searchField else { return event }
            if let window = searchField.window, event.window == window {
                let pointInField = searchField.convert(event.locationInWindow, from: nil)
                if searchField.bounds.contains(pointInField) {
                    return nil // Drop the right-click event so no context menu is ever opened
                }
            }
            return event
        }
        
        // Force initial update to highlight whatever is under the mouse initially
        DispatchQueue.main.async { [weak self] in
            self?.updateHighlightUnderMouse(force: true)
        }
    }
    
    func updateFavoriteState(for repoName: String, isFavorite: Bool) {
        if let rowIdx = tableRepos.firstIndex(where: { $0.repoName == repoName }) {
            tableRepos[rowIdx].isFavorite = isFavorite
            tableView.reloadData(forRowIndexes: IndexSet(integer: rowIdx), columnIndexes: IndexSet(integer: 0))
        }
    }
    
    func updateAllAgeLabels() {
        // High scale optimization (900+ repos): Only update currently visible rows (O(visible) instead of O(total))
        tableView.enumerateAvailableRowViews { rowView, row in
            guard row >= 0 && row < tableRepos.count else { return }
            if let date = tableRepos[row].originalDate {
                let ageInfo = Utils.getReleaseAge(dateString: date)
                tableRepos[row].ageLabel = tableRepos[row].isLoading ? nil : ageInfo.label
                tableRepos[row].ageSeconds = ageInfo.seconds
            }
        }
    }
    
    override func viewWillDisappear() {
        super.viewWillDisappear()
        if let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }
        if let monitor = rightClickMonitor {
            NSEvent.removeMonitor(monitor)
            rightClickMonitor = nil
        }
    }
    
    func updateHighlightUnderMouse(force: Bool = false) {
        guard let window = view.window else { return }
        let mouseLocation = window.mouseLocationOutsideOfEventStream
        
        if !force && mouseLocation == lastMousePosition {
            return
        }
        lastMousePosition = mouseLocation
        
        let locationInTable = tableView.convert(mouseLocation, from: nil)
        let isInsideTable = tableView.bounds.contains(locationInTable)
        
        guard isInsideTable else { return }
        
        let row = tableView.row(at: locationInTable)
        var hitView: RepoMenuItemView? = nil
        if row >= 0, let view = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? RepoMenuItemView {
            hitView = view
        }
        
        if hitView !== currentlyHighlightedRow {
            headerView?.menuDidChangeHighlight(highlightedItem: nil)
            currentlyHighlightedRow?.clearKeyboardFocus()
            currentlyHighlightedRow?.setHighlighted(false)
            currentlyHighlightedRow = hitView
            currentlyHighlightedRow?.setHighlighted(true)
            currentlyHighlightedRowIndex = row >= 0 ? row : nil
        }
    }
    
    func clearHighlight() {
        currentlyHighlightedRow?.clearKeyboardFocus()
        currentlyHighlightedRow?.setHighlighted(false)
        currentlyHighlightedRow = nil
        currentlyHighlightedRowIndex = nil
        headerView?.menuDidChangeHighlight(highlightedItem: nil)
    }
    
    func rebuildMenu(preserveScroll: Bool = false) {
        guard let appDelegate = appDelegate else { return }
        isRebuildingMenu = true
        defer { isRebuildingMenu = false }
        
        let scrollPoint = scrollView.contentView.bounds.origin
        
        // 1. Setup/Update Header
        headerHeightConstraint?.constant = Constants.menuHeaderFooterHeight
        if headerView == nil {
            let hv = HeaderMenuItemView(appDelegate: appDelegate)
            headerContainer.addSubview(hv)
            hv.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                hv.topAnchor.constraint(equalTo: headerContainer.topAnchor),
                hv.leadingAnchor.constraint(equalTo: headerContainer.leadingAnchor),
                hv.trailingAnchor.constraint(equalTo: headerContainer.trailingAnchor),
                hv.bottomAnchor.constraint(equalTo: headerContainer.bottomAnchor)
            ])
            self.headerView = hv
            appDelegate.headerView = hv
            appDelegate.searchField = hv.searchField
            appDelegate.searchField?.delegate = appDelegate
        }
        
        guard let headerView = headerView else { return }
        headerView.updateFontSize()
        
        // Restore previous search query if any
        if !appDelegate.currentSearchQuery.isEmpty && appDelegate.searchField?.stringValue != appDelegate.currentSearchQuery {
            appDelegate.searchField?.stringValue = appDelegate.currentSearchQuery
            headerView.updateSearchOpacity()
        }
        
        // 3. Setup/Update Footer
        footerHeightConstraint?.constant = Constants.menuHeaderFooterHeight
        if footerView == nil {
            let fv = FooterMenuItemView(appDelegate: appDelegate)
            footerContainer.addSubview(fv)
            fv.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                fv.topAnchor.constraint(equalTo: footerContainer.topAnchor),
                fv.leadingAnchor.constraint(equalTo: footerContainer.leadingAnchor),
                fv.trailingAnchor.constraint(equalTo: footerContainer.trailingAnchor),
                fv.bottomAnchor.constraint(equalTo: footerContainer.bottomAnchor)
            ])
            self.footerView = fv
            appDelegate.footerView = fv
        }
        footerView?.updateFontSize()
        footerView?.updateTimeText(appDelegate.getRefreshTitle(), isRefreshing: appDelegate.isRefreshing)
        
        // 4. Get and Sort Data
        let config = ConfigManager.shared.config
        let isSortedByName = config.sortBy == "name"
        var currentLayout = config.menuLayout ?? "columns"
        
        if currentLayout == "hybrid" {
            currentLayout = "columns"
            ConfigManager.shared.config.menuLayout = "columns"
            ConfigManager.shared.saveConfig()
        }
        
        let lowerQuery = appDelegate.currentSearchQuery.lowercased()
        let index = getSearchIndex(for: config.repos)
        let filteredEntries: [SearchIndexEntry]
        if lowerQuery.isEmpty {
            filteredEntries = index
        } else {
            filteredEntries = index.filter { entry in
                entry.lowerName.contains(lowerQuery) || entry.lowerTags.contains(where: { $0.contains(lowerQuery) })
            }
        }
        
        let isSearching = !lowerQuery.isEmpty
        if isSearching {
            let filteredCasks = filteredEntries.filter { $0.repo.source == "brew" }.count
            footerView?.updateRepoCount(filteredCount: filteredEntries.count, totalCount: config.repos.count, filteredCaskCount: filteredCasks)
        } else {
            footerView?.updateRepoCount()
        }
        
        // OPTIMIZATION: Pre-calculate sort keys to avoid expensive date parsing inside the sort closure
        struct SortableRepo {
            let repo: RepoConfig
            let nameKey: String
            let dateKey: Double
            let hasError: Bool
        }
        
        let sortableItems: [SortableRepo] = filteredEntries.map { entry in
            let info = appDelegate.repoCache[entry.repo.name]
            let dateKey: Double
            if let dateStr = info?.date {
                // We use parseDate directly which is slightly faster than getReleaseAge
                dateKey = Utils.parseDate(dateString: dateStr)?.timeIntervalSince1970 ?? 0
            } else {
                dateKey = 0
            }
            
            return SortableRepo(
                repo: entry.repo,
                nameKey: entry.lowerLastName,
                dateKey: dateKey,
                hasError: info?.error != nil
            )
        }
        
        let sortedItems = sortableItems.sorted { r1, r2 in
            // 1. Errors always at the bottom
            if r1.hasError != r2.hasError {
                return !r1.hasError 
            }
            
            // 2. Main sort
            if isSortedByName {
                return r1.nameKey < r2.nameKey
            } else {
                return r1.dateKey > r2.dateKey // Newest first
            }
        }
        
        let sortedRepos = sortedItems.map { $0.repo }
        
        // 5. Build Row Views & Calculate Target Width
        let baseFontSize = (config.menuFontSize ?? Constants.menuBaseFontSize) * Constants.menuScale
        let rawRowHeight: CGFloat = (currentLayout == "cards") ? baseFontSize + (27 * Constants.menuScale) : baseFontSize + (9 * Constants.menuScale)
        let rowHeight: CGFloat = ceil(rawRowHeight)
        let targetWidth = Constants.menuWidth
        self.lastTargetWidth = targetWidth
        
        if sortedRepos.isEmpty {
            let isSearching = !(appDelegate.searchField?.stringValue.isEmpty ?? true)
            noSearchResultsView?.targetWidth = targetWidth
            noSearchResultsView?.configure(suggestedTags: appDelegate.popularTagsCache, isSearching: isSearching)
            noSearchResultsView?.isHidden = false
            tableView.isHidden = true
            scrollView.isHidden = true
            self.tableRepos = []
        } else {
            noSearchResultsView?.isHidden = true
            tableView.isHidden = false
            scrollView.isHidden = false
            
            let lastSeenVersions = UserDefaults.standard.dictionary(forKey: "LastSeenVersions") as? [String: String] ?? [:]
            var newTableData: [RepoDisplayData] = []
            for repoObj in sortedRepos {
                let repoName = repoObj.name
                let info = appDelegate.repoCache[repoName] ?? RepoInfo(name: repoName, error: nil)
                
                var formattedName = repoName
                if !config.showOwner {
                    formattedName = String(repoName.split(separator: "/").last ?? Substring(repoName))
                }
                
                let isError = info.error != nil && !info.error!.isEmpty
                let isLoading = info.version == nil && !isError
                let ageInfo = Utils.getReleaseAge(dateString: info.date)
                
                var isNewUpdate = false
                if !isLoading && !isError {
                    if let currentVersion = info.version, lastSeenVersions[repoName] != currentVersion {
                        isNewUpdate = true
                    }
                }
                
                let daysDiff = ageInfo.seconds.isInfinite ? Int.max : Int(ageInfo.seconds / 86400)
                let thresholdDays = config.newIndicatorDays ?? Constants.newReleaseThresholdDays
                let freshnessColor: NSColor
                if isLoading || isError {
                    freshnessColor = .systemGray
                } else if daysDiff <= thresholdDays {
                    freshnessColor = .systemGreen
                } else if daysDiff <= 90 {
                    freshnessColor = .systemOrange
                } else {
                    freshnessColor = .systemGray
                }
                
                let data = RepoDisplayData(
                    repoName: repoName,
                    formattedName: formattedName,
                    version: info.version,
                    ageLabel: isLoading ? nil : ageInfo.label,
                    ageSeconds: ageInfo.seconds,
                    originalDate: info.date,
                    errorMessage: isError ? info.error : nil,
                    errorCode: isError ? info.errorCode : nil,
                    isLoading: isLoading,
                    caskName: repoObj.cask,
                    freshnessColor: freshnessColor,
                    isNew: isNewUpdate,
                    tags: repoObj.tags ?? [],
                    isFavorite: repoObj.isFavorite ?? false
                )
                newTableData.append(data)
            }
            
            self.tableRepos = newTableData
            self.lastRowHeight = rowHeight
            tableView.reloadData()
        }
        
        // 7. Finalize
        self.view.layoutSubtreeIfNeeded()
        updatePreferredContentSize()
        
        if preserveScroll {
            let contentHeight = tableView.frame.height
            let clipHeight = scrollView.contentView.bounds.height
            let maxScroll = max(0, contentHeight - clipHeight)
            let clampedY = min(scrollPoint.y, maxScroll)
            scrollView.contentView.scroll(to: NSPoint(x: scrollPoint.x, y: clampedY))
        }
        
        // Ensure highlights update correctly as items move under a stationary mouse
        updateHighlightUnderMouse(force: true)
    }
    
    func updatePreferredContentSize() {
        let headerFooterHeight = Constants.menuHeaderFooterHeight * 2
        let screen = (view.window?.screen) ?? NSScreen.main ?? NSScreen.screens.first
        let screenVisibleHeight = screen?.visibleFrame.height ?? 850.0
        let maxSafeMenuHeight = (screenVisibleHeight * 0.88) - headerFooterHeight
        let maxAllowedMenuHeight = min(Constants.menuMaxHeight, maxSafeMenuHeight)
        nrvMaxHeightConstraint?.constant = maxAllowedMenuHeight

        let visibleItemsHeight: CGFloat
        if tableRepos.isEmpty && noSearchResultsView?.isHidden == false {
            // Force layout of the tag cloud so its fittingSize is accurate
            noSearchResultsView?.layoutSubtreeIfNeeded()
            let nrvHeight = noSearchResultsView?.intrinsicContentSize.height ?? 0
            visibleItemsHeight = min(nrvHeight, maxAllowedMenuHeight)
        } else {
            // Use the table height
            visibleItemsHeight = CGFloat(tableRepos.count) * lastRowHeight
        }
        
        let targetScrollHeight = min(visibleItemsHeight, maxAllowedMenuHeight)
        
        // Use a persistent reference to the constraint to avoid leaking/conflicts
        if let existing = scrollView.constraints.first(where: { $0.firstAttribute == .height }) {
            existing.constant = targetScrollHeight
        } else {
            scrollView.heightAnchor.constraint(equalToConstant: targetScrollHeight).isActive = true
        }
        
        let targetWidth = self.lastTargetWidth ?? Constants.menuWidth
        self.preferredContentSize = NSSize(width: targetWidth, height: targetScrollHeight + headerFooterHeight)
        
        if let nrv = noSearchResultsView {
            nrv.targetWidth = targetWidth
        }
        
        // Notify the beer handle to reposition after size changes (e.g. search filtering)
        DispatchQueue.main.async { [weak self] in
            self?.appDelegate?.updateBeerHandleVisibility()
        }
    }
    
    func updateLayoutForScaleChange() {
        headerHeightConstraint?.constant = Constants.menuHeaderFooterHeight
        footerHeightConstraint?.constant = Constants.menuHeaderFooterHeight
        headerView?.updateFontSize()
        footerView?.updateFontSize()
        let screen = (view.window?.screen) ?? NSScreen.main ?? NSScreen.screens.first
        let screenVisibleHeight = screen?.visibleFrame.height ?? 850.0
        let maxSafeMenuHeight = (screenVisibleHeight * 0.88) - (Constants.menuHeaderFooterHeight * 2)
        nrvMaxHeightConstraint?.constant = min(Constants.menuMaxHeight, maxSafeMenuHeight)
        rebuildMenu(preserveScroll: true)
    }
    
    // MARK: - Beer Handle Support
    
    /// The current visible height of the scroll area (repos section).
    /// Returns 0 if there are no repos visible.
    var currentScrollAreaHeight: CGFloat {
        guard !tableRepos.isEmpty else { return 0 }
        if let heightConstraint = scrollView.constraints.first(where: { $0.firstAttribute == .height }) {
            return heightConstraint.constant
        }
        return scrollView.frame.height
    }
    
    /// The frame of the scroll area in screen coordinates, for positioning the beer handle.
    var scrollAreaFrameInScreenCoordinates: NSRect {
        guard let window = scrollView.window else { return .zero }
        let frameInWindow = scrollView.convert(scrollView.bounds, to: nil)
        return window.convertToScreen(frameInWindow)
    }
    
    private var lastTargetWidth: CGFloat?
    
    var noSearchResultsView: NoSearchResultsView?
    var repoViews: [RepoMenuItemView] {
        // Return only currently visible rows
        var views: [RepoMenuItemView] = []
        tableView.enumerateAvailableRowViews { rowView, row in
            if let cell = rowView.view(atColumn: 0) as? RepoMenuItemView {
                views.append(cell)
            }
        }
        return views
    }

    // MARK: - Keyboard Navigation
    
    func moveHighlight(direction: Int) {
        let total = tableRepos.count
        guard total > 0 else { return }
        
        let hasQuickAdd = (headerView?.quickAddRepoStr != nil)
        
        if let currentIdx = currentlyHighlightedRowIndex {
            let nextIndex = currentIdx + direction
            if nextIndex < 0 {
                // Moving up from index 0
                if hasQuickAdd {
                    // Highlight the header instead!
                    clearHighlight()
                    headerView?.menuDidChangeHighlight(highlightedItem: headerView)
                } else {
                    // Stay at row 0 (do nothing)
                }
            } else if nextIndex >= total {
                // Stay at total - 1 (do nothing)
            } else {
                // Move to nextIndex
                headerView?.menuDidChangeHighlight(highlightedItem: nil)
                
                if let prevView = tableView.view(atColumn: 0, row: currentIdx, makeIfNecessary: false) as? RepoMenuItemView {
                    prevView.clearKeyboardFocus()
                    prevView.setHighlighted(false)
                }
                
                currentlyHighlightedRowIndex = nextIndex
                tableView.scrollRowToVisible(nextIndex)
                
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    guard self.currentlyHighlightedRowIndex == nextIndex else { return }
                    
                    if let nextView = self.tableView.view(atColumn: 0, row: nextIndex, makeIfNecessary: true) as? RepoMenuItemView {
                        self.currentlyHighlightedRow?.clearKeyboardFocus()
                        self.currentlyHighlightedRow?.setHighlighted(false)
                        self.currentlyHighlightedRow = nextView
                        nextView.setHighlighted(true)
                    }
                }
            }
        } else {
            // No highlighted row currently
            if hasQuickAdd && headerView?.lastHighlightState == true {
                // If the header was highlighted
                if direction > 0 {
                    // Moving down from header -> highlight row 0
                    headerView?.menuDidChangeHighlight(highlightedItem: nil)
                    currentlyHighlightedRowIndex = 0
                    tableView.scrollRowToVisible(0)
                    
                    DispatchQueue.main.async { [weak self] in
                        guard let self = self else { return }
                        guard self.currentlyHighlightedRowIndex == 0 else { return }
                        
                        if let nextView = self.tableView.view(atColumn: 0, row: 0, makeIfNecessary: true) as? RepoMenuItemView {
                            self.currentlyHighlightedRow?.clearKeyboardFocus()
                            self.currentlyHighlightedRow?.setHighlighted(false)
                            self.currentlyHighlightedRow = nextView
                            nextView.setHighlighted(true)
                        }
                    }
                } else {
                    // Moving up from header -> do nothing
                }
            } else {
                // Nothing highlighted yet (e.g. initial state)
                let startIdx = direction > 0 ? 0 : total - 1
                currentlyHighlightedRowIndex = startIdx
                tableView.scrollRowToVisible(startIdx)
                
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    guard self.currentlyHighlightedRowIndex == startIdx else { return }
                    
                    if let nextView = self.tableView.view(atColumn: 0, row: startIdx, makeIfNecessary: true) as? RepoMenuItemView {
                        self.currentlyHighlightedRow?.clearKeyboardFocus()
                        self.currentlyHighlightedRow?.setHighlighted(false)
                        self.currentlyHighlightedRow = nextView
                        nextView.setHighlighted(true)
                    }
                }
            }
        }
    }
    
    enum RepoAction {
        case open, install, notes, delete, copy, favorite, refresh
    }
    
    func triggerActionOnHighlighted(_ action: RepoAction) {
        guard let idx = currentlyHighlightedRowIndex,
              let row = tableView.view(atColumn: 0, row: idx, makeIfNecessary: false) as? RepoMenuItemView else { return }
        
        switch action {
        case .open:
            row.openRepoClicked()
        case .install:
            row.installClicked()
        case .notes:
            row.notesClicked()
        case .delete:
            row.deleteClicked()
        case .copy:
            let repoName = row.displayData.repoName
            let url = "https://github.com/\(repoName)"
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url, forType: .string)
        case .favorite:
            row.toggleFavorite()
        case .refresh:
            row.refreshClicked()
        }
    }
    
    // MARK: - Horizontal Button Focus (←→)
    
    /// Moves the keyboard focus ring across the action buttons of the highlighted row.
    /// direction: -1 for left, +1 for right
    func moveButtonFocus(direction: Int) {
        guard let idx = currentlyHighlightedRowIndex,
              let row = tableView.view(atColumn: 0, row: idx, makeIfNecessary: false) as? RepoMenuItemView else { return }
        let buttons = row.actionButtons
        guard !buttons.isEmpty else { return }
        
        let current = row.focusedButtonIndex
        let next: Int
        
        if let cur = current {
            next = cur + direction
            if next < 0 || next >= buttons.count {
                // Went past the edge — unfocus all buttons (back to row-level)
                row.clearKeyboardFocus()
                return
            }
        } else {
            // No button focused yet — enter from the appropriate end
            next = direction > 0 ? 0 : buttons.count - 1
        }
        
        row.setKeyboardFocus(index: next)
    }
    
    /// Triggers the currently focused button on the highlighted row.
    /// Returns true if an action was triggered.
    func triggerFocusedButton() -> Bool {
        guard let idx = currentlyHighlightedRowIndex,
              let row = tableView.view(atColumn: 0, row: idx, makeIfNecessary: false) as? RepoMenuItemView,
              row.focusedButtonIndex != nil else {
            return false
        }
        row.triggerFocusedAction()
        return true
    }
    
    /// Clears button focus on the current row (used when switching rows with ↑↓).
    func clearButtonFocus() {
        if let idx = currentlyHighlightedRowIndex,
           let row = tableView.view(atColumn: 0, row: idx, makeIfNecessary: false) as? RepoMenuItemView {
            row.clearKeyboardFocus()
        }
    }
    
    // MARK: - Metal Liquid-Crystal Reflection Effect
    
    /// Coordinates a continuous, liquid-crystal reflection sweeping horizontally from left to right
    /// across the active windows/views using a shared clock and speed:
    /// Notes/Settings (if open) -> Header & Footer in parallel (skipping repo list) -> Beer Handle (if visible).
    func triggerLiquidGlassReflection(duration totalDuration: TimeInterval = 1.3, force: Bool = false) {
        guard totalDuration > 0, force || Constants.sheenEffectEnabled,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        guard let appDelegate = appDelegate else { return }
        
        struct Participant {
            let screenMinX: CGFloat
            let screenMaxX: CGFloat
            let localWidth: CGFloat
            let height: CGFloat
            let sweep: (_ delay: TimeInterval, _ duration: TimeInterval, _ startX: CGFloat, _ endX: CGFloat) -> Void
        }
        
        var participants: [Participant] = []
        
        // 1. Leftmost: Secondary Popover (Release Notes or Settings, if open)
        if let notesPopover = appDelegate.releaseNotesPopover,
           notesPopover.isShown,
           let notesVC = notesPopover.contentViewController as? ReleaseNotesViewController,
           notesVC.isViewLoaded,
           let win = notesVC.view.window {
            let notesView = notesVC.view
            let screenRect = win.convertToScreen(notesView.convert(notesView.bounds, to: nil))
            participants.append(Participant(
                screenMinX: screenRect.minX,
                screenMaxX: screenRect.maxX,
                localWidth: notesView.bounds.width,
                height: notesView.bounds.height,
                sweep: { delay, dur, startX, endX in
                    notesVC.sweepSheen(delay: delay, duration: dur, startX: startX, endX: endX)
                }
            ))
        } else if let settingsPopover = appDelegate.settingsPopover,
                  settingsPopover.isShown,
                  let settingsVC = settingsPopover.contentViewController as? SettingsViewController,
                  settingsVC.isViewLoaded,
                  let win = settingsVC.view.window {
            let settingsView = settingsVC.view
            let screenRect = win.convertToScreen(settingsView.convert(settingsView.bounds, to: nil))
            participants.append(Participant(
                screenMinX: screenRect.minX,
                screenMaxX: screenRect.maxX,
                localWidth: settingsView.bounds.width,
                height: settingsView.bounds.height,
                sweep: { delay, dur, startX, endX in
                    settingsVC.sweepSheen(delay: delay, duration: dur, startX: startX, endX: endX)
                }
            ))
        }
        
        // 2. Center: Header and Footer (skipping repo list!)
        if let header = appDelegate.headerView, let win = header.window {
            let screenRect = win.convertToScreen(header.convert(header.bounds, to: nil))
            participants.append(Participant(
                screenMinX: screenRect.minX,
                screenMaxX: screenRect.maxX,
                localWidth: header.bounds.width,
                height: header.bounds.height,
                sweep: { delay, dur, startX, endX in
                    header.sweepSheen(delay: delay, duration: dur, startX: startX, endX: endX)
                }
            ))
        }
        
        if let footer = appDelegate.footerView, let win = footer.window {
            let screenRect = win.convertToScreen(footer.convert(footer.bounds, to: nil))
            participants.append(Participant(
                screenMinX: screenRect.minX,
                screenMaxX: screenRect.maxX,
                localWidth: footer.bounds.width,
                height: footer.bounds.height,
                sweep: { delay, dur, startX, endX in
                    footer.sweepSheen(delay: delay, duration: dur, startX: startX, endX: endX)
                }
            ))
        }
        
        // 3. Rightmost: Beer Handle (ASA), if visible
        if let handle = appDelegate.beerHandle, handle.isCurrentlyVisible {
            let frame = handle.dockedFrame ?? handle.frame
            participants.append(Participant(
                screenMinX: frame.minX,
                screenMaxX: frame.maxX,
                localWidth: frame.width,
                height: frame.height,
                sweep: { delay, dur, startX, endX in
                    handle.sweepSheen(delay: delay, duration: dur, startX: startX, endX: endX)
                }
            ))
        }
        
        guard !participants.isEmpty else { return }
        
        let globalMinX = participants.map { $0.screenMinX }.min() ?? 0
        let globalMaxX = participants.map { $0.screenMaxX }.max() ?? 0
        let totalSpan = globalMaxX - globalMinX
        guard totalSpan > 10 else { return }
        
        let margin = SheenOverlayView.sweepMargin(for: participants.map(\.height).max() ?? 0)
        let sweepStart = CACurrentMediaTime() + 0.02
        let totalTravel = totalSpan + (2.0 * margin)
        let globalSpeed = totalTravel / CGFloat(totalDuration)
        
        for p in participants {
            let localStartX = -margin
            let localEndX = p.localWidth + margin
            
            let startTime = sweepStart + Double((p.screenMinX - globalMinX) / globalSpeed)
            let delay = startTime - CACurrentMediaTime()
            let duration = Double((p.localWidth + (2.0 * margin)) / globalSpeed)
            
            p.sweep(delay, duration, localStartX, localEndX)
        }
    }
    
    /// Triggers a liquid-crystal reflection sweep across the active menu components.
    func triggerSheen(duration: TimeInterval = 1.3, force: Bool = false) {
        triggerLiquidGlassReflection(duration: duration, force: force)
    }
    
    /// Starts the exact 1-minute anchored timer for the liquid crystal reflection while the menu is open.
    func startSheenMinuteTimer() {
        stopSheenMinuteTimer()
        guard Constants.sheenEffectEnabled else { return }
        
        let now = Date()
        let cal = Calendar.current
        let seconds = cal.component(.second, from: now)
        let nanoseconds = cal.component(.nanosecond, from: now)
        let delayToNextMinute = max(1.0, Double(60 - seconds) - (Double(nanoseconds) / 1_000_000_000.0))
        
        let timer = Timer(timeInterval: delayToNextMinute, repeats: false) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.appDelegate?.mainPopover?.isShown == true else { return }
                self.triggerLiquidGlassReflection()
                self.scheduleRecurringSheenTimer()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.sheenMinuteTimer = timer
    }
    
    private func scheduleRecurringSheenTimer() {
        sheenMinuteTimer?.invalidate()
        let timer = Timer(timeInterval: 60.0, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.appDelegate?.mainPopover?.isShown == true else {
                    self?.stopSheenMinuteTimer()
                    return
                }
                self.triggerLiquidGlassReflection()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.sheenMinuteTimer = timer
    }
    
    /// Stops and invalidates the sheen timer immediately to ensure zero idle overhead.
    func stopSheenMinuteTimer() {
        sheenMinuteTimer?.invalidate()
        sheenMinuteTimer = nil
    }
}

extension MainPopoverViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        return tableRepos.count
    }
    
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let appDelegate = appDelegate, row < tableRepos.count else { return nil }
        let data = tableRepos[row]
        let config = ConfigManager.shared.config
        let currentLayout = config.menuLayout ?? "columns"
        let fontSize = config.menuFontSize ?? Constants.menuBaseFontSize
        
        // Layout+fontSize-specific identifier ensures recycled cells always match
        // the current visual configuration, avoiding stale constraint/sizing issues.
        let identifier = NSUserInterfaceItemIdentifier("RepoRow-\(currentLayout)-\(fontSize)")
        
        let cellView: RepoMenuItemView
        if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? RepoMenuItemView {
            reused.reconfigure(with: data)
            cellView = reused
        } else {
            cellView = RepoMenuItemView(repoName: data.repoName, displayData: data, layout: currentLayout, appDelegate: appDelegate)
            cellView.identifier = identifier
        }
        
        if let highlightedIndex = currentlyHighlightedRowIndex, highlightedIndex == row {
            cellView.setHighlighted(true)
            currentlyHighlightedRow = cellView
        } else {
            cellView.setHighlighted(false)
        }
        
        return cellView
    }
    
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        return lastRowHeight
    }
}

class FlippedClipView: NSClipView {
    override var isFlipped: Bool { true }
}

/// Specialized flipped view to ensure top-to-bottom layout for tag clouds
class MainPopoverFlippedView: NSView {
    override var isFlipped: Bool { true }
}


/// Custom view that handles keyboard shortcuts when no other view (like search field) does.
class MainPopoverView: NSView {
    weak var appDelegate: AppDelegate?
    
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let appDelegate = appDelegate, appDelegate.handleGlobalShortcuts(with: event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
    
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        appDelegate?.beerHandle?.syncAppearance(with: effectiveAppearance)
    }
}

extension MainPopoverViewController: NSWindowDelegate {
    override func viewDidAppear() {
        super.viewDidAppear()
        if let window = view.window {
            window.delegate = self
        }
    }
}
