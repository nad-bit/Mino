import Cocoa

class ResponsiveImageAttachment: NSTextAttachment {
    override func attachmentBounds(for textContainer: NSTextContainer?, proposedLineFragment lineFrag: NSRect, glyphPosition position: CGPoint, characterIndex charIndex: Int) -> NSRect {
        // Explicit sizes reserve space while an image is loading.
        let baseSize = (bounds.width > 0 && bounds.height > 0) ? bounds.size : image?.size ?? NSSize(width: 1, height: 1)

        // Use textContainer width, fallback to the line fragment width
        let containerWidth = textContainer?.size.width ?? lineFrag.width
        let maxWidth = max(containerWidth, 0)
        
        if maxWidth > 0 && baseSize.width > maxWidth {
            let ratio = maxWidth / baseSize.width
            return NSRect(x: 0, y: 0, width: maxWidth, height: baseSize.height * ratio)
        }
        
        return NSRect(x: 0, y: 0, width: baseSize.width, height: baseSize.height)
    }
}

/// NSTextField subclass that shows a pointing-hand cursor on hover.
/// Used for the version pill in the Release Notes window.
class ClickableTextField: NSTextField {
    var onHover: ((Bool) -> Void)?
    
    private var trackingArea: NSTrackingArea?
    
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
    
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old = trackingArea { removeTrackingArea(old) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }
    
    override func mouseEntered(with event: NSEvent) {
        onHover?(true)
    }
    
    override func mouseExited(with event: NSEvent) {
        onHover?(false)
    }
}

class ClickableTagPill: ClickableTextField {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        updateDefaultAppearance()
        setupHover()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        updateDefaultAppearance()
        setupHover()
    }
    
    func updateDefaultAppearance() {
        self.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.14)
        self.textColor = .labelColor
        self.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.3).cgColor
    }
    
    private func setupHover() {
        self.onHover = { [weak self] isHovered in
            guard let self = self else { return }
            if isHovered {
                self.backgroundColor = .controlAccentColor
                self.textColor = .white
                self.layer?.borderColor = NSColor.controlAccentColor.cgColor
            } else {
                self.updateDefaultAppearance()
            }
        }
    }
}
class ClickableAssetRow: NSView {
    var onClick: (() -> Void)?
    private var trackingArea: NSTrackingArea?
    private var isHovered: Bool = false
    private(set) var isKeyboardFocused: Bool = false
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 8
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.cornerRadius = 8
    }
    
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
    
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old = trackingArea { removeTrackingArea(old) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }
    
    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateAppearanceState()
    }
    
    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateAppearanceState()
    }
    
    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
    
    func updateHoverState() {
        guard let window = window else {
            isHovered = false
            updateAppearanceState()
            return
        }
        let mouseLocation = window.mouseLocationOutsideOfEventStream
        let localPoint = convert(mouseLocation, from: nil)
        isHovered = bounds.contains(localPoint)
        updateAppearanceState()
    }
    
    func setKeyboardFocused(_ focused: Bool) {
        isKeyboardFocused = focused
        updateAppearanceState()
    }
    
    private func updateAppearanceState() {
        if isKeyboardFocused {
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.15).cgColor
            layer?.borderWidth = 1.5
            layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.65).cgColor
        } else if isHovered {
            layer?.backgroundColor = NSColor.textColor.withAlphaComponent(0.08).cgColor
            layer?.borderWidth = 0
            layer?.borderColor = nil
        } else {
            layer?.backgroundColor = nil
            layer?.borderWidth = 0
            layer?.borderColor = nil
        }
    }
}

class ReleaseNotesView: NSView {
    weak var viewController: ReleaseNotesViewController?
    override var acceptsFirstResponder: Bool { true }
    
    override func cancelOperation(_ sender: Any?) {
        if let popover = (NSApp.delegate as? AppDelegate)?.releaseNotesPopover {
            popover.close()
        }
    }
    
    override func keyDown(with event: NSEvent) {
        if let vc = viewController, vc.handleKeyDown(with: event) {
            return
        }
        if let appDelegate = NSApp.delegate as? AppDelegate, appDelegate.handleGlobalShortcuts(with: event) {
            return
        }
        super.keyDown(with: event)
    }
    
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let vc = viewController, vc.handleKeyDown(with: event) {
            return true
        }
        if let appDelegate = NSApp.delegate as? AppDelegate, appDelegate.handleGlobalShortcuts(with: event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private final class NonVibrantLabel: NSTextField {
    override var allowsVibrancy: Bool { false }
}

class ReleaseNotesViewController: NSViewController, NSTextViewDelegate {
    private var textView: ReleaseNotesTextView!
    private var titleLabel: NSTextField!
    private(set) var descriptionLabel: NSTextField!
    private var modeSegmentedControl: NSSegmentedControl!
    private var tagsFooterView: WrappingTagsView!
    private(set) var headerBox: NSBox!
    private(set) var footerBox: NSBox!
    private var assetsBox: NSBox!
    private var assetsContainerView: NSStackView!
    private var assetsScrollView: NSScrollView!
    private(set) var currentRepoName: String?
    private(set) var currentAssets: [ReleaseAsset]?
    private var repoReleasesURL: URL?
    private var activeDownloadTasks: [String: Task<Void, Never>] = [:]
    private var viewWidthConstraint: NSLayoutConstraint?
    private var assetsMinimumWidth: NSLayoutConstraint?
    private var savedScrollOrigin: NSPoint?
    private var savedAssetsScrollOrigin: NSPoint?
    
    private struct NotesImage {
        let url: String
        let marker: String
        let size: NSSize
    }

    private typealias ImageSlot = (range: NSRange, size: NSSize)
    private var imageLoadTask: Task<Void, Never>?

    // Liquid-crystal reflection overlays (scoped to header and tags cards)
    private let headerSheenOverlay = SheenOverlayView()
    private let footerSheenOverlay = SheenOverlayView()
    
    init() {
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func createCardBox(for innerView: NSView, padding: NSEdgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)) -> NSBox {
        let box = NSBox()
        box.boxType = .custom
        box.cornerRadius = 10
        box.borderWidth = 1
        box.borderColor = NSColor.separatorColor.withAlphaComponent(0.20)
        box.fillColor = NSColor.windowBackgroundColor.withAlphaComponent(0.35)
        box.titlePosition = .noTitle
        box.translatesAutoresizingMaskIntoConstraints = false
        
        guard let cv = box.contentView else { return box }
        
        innerView.translatesAutoresizingMaskIntoConstraints = false
        cv.addSubview(innerView)
        
        NSLayoutConstraint.activate([
            innerView.topAnchor.constraint(equalTo: cv.topAnchor, constant: padding.top),
            innerView.bottomAnchor.constraint(equalTo: cv.bottomAnchor, constant: -padding.bottom),
            innerView.leadingAnchor.constraint(equalTo: cv.leadingAnchor, constant: padding.left),
            innerView.trailingAnchor.constraint(equalTo: cv.trailingAnchor, constant: -padding.right)
        ])
        
        return box
    }

    private func attachSheen(_ overlay: SheenOverlayView, to box: NSBox) {
        guard let contentView = box.contentView else { return }
        contentView.wantsLayer = true
        contentView.layer?.cornerRadius = max(0, box.cornerRadius - box.borderWidth)
        contentView.layer?.masksToBounds = true
        overlay.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(overlay, positioned: .above, relativeTo: nil)
        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: contentView.topAnchor),
            overlay.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }
    
    override func loadView() {
        let view = ReleaseNotesView(frame: NSRect(x: 0, y: 0, width: Constants.notesWindowWidth, height: Constants.notesWindowHeight))
        view.viewController = self
        self.view = view
        
        let mainStack = NSStackView()
        mainStack.orientation = .vertical
        mainStack.alignment = .centerX
        mainStack.spacing = 12
        mainStack.edgeInsets = NSEdgeInsets(top: 16, left: 0, bottom: 16, right: 0)
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(mainStack)
        
        let widthConstraint = view.widthAnchor.constraint(equalToConstant: Constants.notesWindowWidth)
        self.viewWidthConstraint = widthConstraint
        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: view.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            widthConstraint
        ])
        
        // --- 1. Header Card (Title + Description inside box) ---
        let headerStack = NSStackView()
        headerStack.orientation = .vertical
        headerStack.alignment = .centerX
        headerStack.spacing = 4
        headerStack.translatesAutoresizingMaskIntoConstraints = false
        
        titleLabel = NSTextField(labelWithString: "")
        titleLabel.font = .systemFont(ofSize: 21, weight: .bold)
        titleLabel.alignment = .center
        titleLabel.maximumNumberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        headerStack.addArrangedSubview(titleLabel)
        titleLabel.widthAnchor.constraint(equalTo: headerStack.widthAnchor).isActive = true
        
        descriptionLabel = NonVibrantLabel(labelWithString: "")
        descriptionLabel.font = .systemFont(ofSize: 12.5 * Constants.menuScale, weight: .regular)
        // Resolve dynamically so Light/Dark and High Contrast switches stay consistent without vibrancy.
        descriptionLabel.textColor = NSColor(name: nil) { appearance in
            var resolved = NSColor.labelColor
            appearance.performAsCurrentDrawingAppearance {
                let base = NSColor.labelColor
                resolved = (base.usingColorSpace(.sRGB) ?? base).withAlphaComponent(0.75)
            }
            return resolved
        }
        descriptionLabel.alignment = .center
        descriptionLabel.lineBreakMode = .byWordWrapping
        descriptionLabel.maximumNumberOfLines = 0
        descriptionLabel.preferredMaxLayoutWidth = Constants.notesWindowWidth - (76 * Constants.menuScale)
        descriptionLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        descriptionLabel.translatesAutoresizingMaskIntoConstraints = false
        descriptionLabel.isHidden = true
        headerStack.addArrangedSubview(descriptionLabel)
        descriptionLabel.widthAnchor.constraint(equalTo: headerStack.widthAnchor).isActive = true
        
        headerBox = createCardBox(for: headerStack, padding: NSEdgeInsets(top: 12, left: 16, bottom: 12, right: 16))
        attachSheen(headerSheenOverlay, to: headerBox)
        mainStack.addArrangedSubview(headerBox)
        headerBox.widthAnchor.constraint(equalTo: mainStack.widthAnchor, constant: -40).isActive = true
        
        // --- Segmented Navigation Control (Notas / Archivos) ---
        modeSegmentedControl = NSSegmentedControl(labels: [Translations.get("tabNotes"), Translations.get("tabAssets")], trackingMode: .selectOne, target: self, action: #selector(segmentChanged(_:)))
        modeSegmentedControl.selectedSegment = 0
        updateSegmentedControlFontSize()
        modeSegmentedControl.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(modeSegmentedControl)
        
        // --- 2. Body (ScrollView + TextView) ---
        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        mainStack.addArrangedSubview(scrollView)
        scrollView.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
        
        // Dynamic height: allow the scrollview to expand and fill all available space
        scrollView.setContentHuggingPriority(.defaultLow, for: .vertical)
        scrollView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        
        textView = ReleaseNotesTextView()
        textView.viewController = self
        textView.delegate = self
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.textColor = .labelColor
        textView.textContainerInset = NSSize(width: 25, height: 10)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        
        // Disable Font Panel, Touch Bar sync, spell checking and undo
        // to prevent 100% CPU spikes during mouse drag text selection
        textView.usesFontPanel = false
        textView.usesRuler = false
        textView.usesFindBar = false
        textView.isIncrementalSearchingEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.allowsUndo = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        
        scrollView.documentView = textView
        
        // --- 3. Assets Body (Full height list of release assets, right-edge scrollbar) ---
        assetsContainerView = NSStackView()
        assetsContainerView.orientation = .vertical
        assetsContainerView.alignment = .centerX
        assetsContainerView.spacing = 6
        assetsContainerView.edgeInsets = NSEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        assetsContainerView.translatesAutoresizingMaskIntoConstraints = false
        
        assetsScrollView = NSScrollView()
        assetsScrollView.translatesAutoresizingMaskIntoConstraints = false
        assetsScrollView.hasVerticalScroller = true
        assetsScrollView.borderType = .noBorder
        assetsScrollView.drawsBackground = false
        assetsScrollView.documentView = assetsContainerView
        
        mainStack.addArrangedSubview(assetsScrollView)
        assetsScrollView.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
        let assetsWidth = assetsContainerView.widthAnchor.constraint(equalTo: assetsScrollView.contentView.widthAnchor)
        assetsWidth.priority = .defaultHigh
        let assetsMinimumWidth = assetsContainerView.widthAnchor.constraint(greaterThanOrEqualToConstant: 0)
        self.assetsMinimumWidth = assetsMinimumWidth
        NSLayoutConstraint.activate([assetsWidth, assetsMinimumWidth])
        assetsScrollView.setContentHuggingPriority(.defaultLow, for: .vertical)
        assetsScrollView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        assetsScrollView.isHidden = true
        
        // Listen to scroll bounds changes to fix stationary mouse hover highlight
        assetsScrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(assetsScrollViewDidScroll(_:)), name: NSView.boundsDidChangeNotification, object: assetsScrollView.contentView)
        
        // --- 4. Footer Card (Tags inside box) ---
        tagsFooterView = WrappingTagsView()
        tagsFooterView.translatesAutoresizingMaskIntoConstraints = false
        
        footerBox = createCardBox(for: tagsFooterView, padding: NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12))
        attachSheen(footerSheenOverlay, to: footerBox)
        mainStack.addArrangedSubview(footerBox)
        footerBox.widthAnchor.constraint(equalTo: mainStack.widthAnchor, constant: -40).isActive = true
        
        tagsFooterView.onTagSelected = { [weak self] tag in
            guard let self = self else { return }
            
            // Close notes and open main menu filtered by tag
            if let appDelegate = NSApp.delegate as? AppDelegate {
                // If it's a popover, close it
                if let window = self.view.window, let popover = window.value(forKey: "popover") as? NSPopover {
                    popover.close()
                } else {
                    self.view.window?.close()
                }
                
                let cleanTag = tag.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
                let query = cleanTag
                
                appDelegate.currentSearchQuery = query
                appDelegate.searchField?.stringValue = query
                appDelegate.filterMenuBySearchQuery(query)
                appDelegate.headerView?.updateSearchOpacity()
                
                if !appDelegate.popoverIsOpen {
                    appDelegate.togglePopover(nil)
                }
            }
        }
        
        syncScaleGeometry()
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(configDidUpdate), name: Notification.Name("ConfigChanged"), object: nil)
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc private func configDidUpdate() {
        if let repoName = currentRepoName,
           let info = (NSApp.delegate as? AppDelegate)?.repoCache[repoName] {
            loadNotes(for: info, preserveState: true)
        }
    }
    
    override func viewDidAppear() {
        super.viewDidAppear()
        self.view.window?.acceptsMouseMovedEvents = true
        self.view.window?.makeFirstResponder(self.view)
    }
    
    @objc func openReleases() {
        guard let url = repoReleasesURL else { return }
        self.view.window?.close()
        NSWorkspace.shared.open(url)
    }
    
    // MARK: - Keyboard Navigation (Player 2: WASD + Space, Tab, Esc)
    
    private(set) var selectedAssetIndex: Int?
    
    var assetRows: [ClickableAssetRow] {
        assetsContainerView.arrangedSubviews.compactMap { $0 as? ClickableAssetRow }
    }
    
    func handleKeyDown(with event: NSEvent) -> Bool {
        // 1. ESC -> Close popover
        if event.keyCode == 53 {
            if let popover = (NSApp.delegate as? AppDelegate)?.releaseNotesPopover {
                popover.close()
                return true
            }
        }
        
        // 2. TAB -> Switch between Notas and Archivos
        if event.keyCode == 48 {
            toggleSegment()
            return true
        }
        
        // 3. 'A' (keyCode 0) -> Switch to Notas (Left segment)
        if event.keyCode == 0 {
            if modeSegmentedControl.selectedSegment != 0 {
                modeSegmentedControl.selectedSegment = 0
                segmentChanged(modeSegmentedControl)
                return true
            }
        }
        
        // 4. 'D' (keyCode 2) -> Switch to Archivos (Right segment)
        if event.keyCode == 2 {
            if modeSegmentedControl.selectedSegment != 1 && modeSegmentedControl.isEnabled(forSegment: 1) {
                modeSegmentedControl.selectedSegment = 1
                segmentChanged(modeSegmentedControl)
                return true
            }
        }
        
        let isAssetsMode = modeSegmentedControl.selectedSegment == 1
        
        if isAssetsMode {
            switch event.keyCode {
            case 1: // 'S' -> Next file
                moveAssetSelection(direction: 1)
                return true
            case 13: // 'W' -> Previous file
                moveAssetSelection(direction: -1)
                return true
            case 49: // Space -> Download selected file
                if downloadSelectedAsset() {
                    return true
                }
            default:
                break
            }
        } else {
            switch event.keyCode {
            case 1: // 'S' -> Scroll notes down
                scrollNotes(direction: 1)
                return true
            case 13: // 'W' -> Scroll notes up
                scrollNotes(direction: -1)
                return true
            case 116: // Page Down
                scrollNotes(direction: 8)
                return true
            case 121: // Page Up
                scrollNotes(direction: -8)
                return true
            case 115: // Home
                scrollNotesToTop()
                return true
            case 119: // End
                scrollNotesToEnd()
                return true
            default:
                break
            }
        }
        
        // Unhandled keys (Arrows 123-126, Return 36, etc.) return false
        // so Player 1 can navigate and launch actions on the main repo list!
        return false
    }
    
    func toggleSegment() {
        if modeSegmentedControl.selectedSegment == 0 {
            guard modeSegmentedControl.isEnabled(forSegment: 1) else { return }
            modeSegmentedControl.selectedSegment = 1
        } else {
            modeSegmentedControl.selectedSegment = 0
        }
        segmentChanged(modeSegmentedControl)
    }
    
    func moveAssetSelection(direction: Int) {
        let rows = assetRows
        guard !rows.isEmpty else { return }
        if let current = selectedAssetIndex {
            let next = max(0, min(rows.count - 1, current + direction))
            selectAsset(at: next)
        } else {
            selectAsset(at: direction > 0 ? 0 : rows.count - 1)
        }
    }
    
    func selectAsset(at index: Int) {
        let rows = assetRows
        guard index >= 0 && index < rows.count else { return }
        selectedAssetIndex = index
        for (i, row) in rows.enumerated() {
            row.setKeyboardFocused(i == index)
        }
        rows[index].scrollToVisible(rows[index].bounds)
    }
    
    func clearAssetFocus() {
        selectedAssetIndex = nil
        for row in assetRows {
            row.setKeyboardFocused(false)
        }
    }
    
    func downloadSelectedAsset() -> Bool {
        guard let idx = selectedAssetIndex,
              let assets = currentAssets,
              idx < assets.count else { return false }
        downloadAssetClicked(assets[idx])
        return true
    }
    
    func scrollNotes(direction: Int) {
        guard let clipView = textView.enclosingScrollView?.contentView else { return }
        let currentOrigin = clipView.bounds.origin
        let delta = CGFloat(direction) * 45.0
        let docHeight = textView.bounds.height
        let clipHeight = clipView.bounds.height
        let maxY = max(0, docHeight - clipHeight)
        let targetY = max(0, min(maxY, currentOrigin.y + delta))
        clipView.scroll(to: NSPoint(x: currentOrigin.x, y: targetY))
        textView.enclosingScrollView?.reflectScrolledClipView(clipView)
    }
    
    func scrollNotesToTop() {
        guard let clipView = textView.enclosingScrollView?.contentView else { return }
        clipView.scroll(to: NSPoint(x: clipView.bounds.origin.x, y: 0))
        textView.enclosingScrollView?.reflectScrolledClipView(clipView)
    }
    
    func scrollNotesToEnd() {
        guard let clipView = textView.enclosingScrollView?.contentView else { return }
        let docHeight = textView.bounds.height
        let clipHeight = clipView.bounds.height
        let maxY = max(0, docHeight - clipHeight)
        clipView.scroll(to: NSPoint(x: clipView.bounds.origin.x, y: maxY))
        textView.enclosingScrollView?.reflectScrolledClipView(clipView)
    }
    
    @objc private func segmentChanged(_ sender: NSSegmentedControl) {
        let showNotes = sender.selectedSegment == 0
        if let scrollView = textView.enclosingScrollView {
            scrollView.isHidden = !showNotes
        }
        assetsScrollView.isHidden = showNotes
        clearAssetFocus()
    }
    
    @objc private func assetsScrollViewDidScroll(_ notification: Notification) {
        for view in assetsContainerView.arrangedSubviews {
            if let row = view as? ClickableAssetRow {
                row.updateHoverState()
            }
        }
    }
    
    private func updateSegmentedControlFontSize() {
        let baseFontSize = (ConfigManager.shared.config.menuFontSize ?? Constants.menuBaseFontSize) * Constants.menuScale
        let offset = baseFontSize - (13.0 * Constants.menuScale)
        let segFontSize = max(11.0 * Constants.menuScale, min(24.0 * Constants.menuScale, (13.0 * Constants.menuScale) + (offset * 0.4)))
        modeSegmentedControl.font = NSFont.systemFont(ofSize: segFontSize, weight: .medium)
        if baseFontSize <= 12 * Constants.menuScale {
            modeSegmentedControl.controlSize = .small
        } else if baseFontSize >= 19 * Constants.menuScale {
            modeSegmentedControl.controlSize = .large
        } else {
            modeSegmentedControl.controlSize = .regular
        }
    }
    
    func loadNotes(for info: RepoInfo, preserveState: Bool = false, isLoadingBody: Bool = false) {
        syncScaleGeometry()
        let previousSegment = preserveState ? modeSegmentedControl.selectedSegment : 0
        self.savedScrollOrigin = preserveState ? textView.enclosingScrollView?.contentView.bounds.origin : nil
        self.savedAssetsScrollOrigin = preserveState ? assetsScrollView.contentView.bounds.origin : nil
        
        self.currentRepoName = info.name
        self.currentAssets = info.assets
        
        // Navigation segment (preserve user's active tab when scaling)
        modeSegmentedControl.selectedSegment = previousSegment
        let showNotes = (previousSegment == 0)
        if let scrollView = textView.enclosingScrollView {
            scrollView.isHidden = !showNotes
        }
        assetsScrollView.isHidden = showNotes
        
        let hasAssets = info.assets != nil && !info.assets!.isEmpty
        modeSegmentedControl.setEnabled(hasAssets, forSegment: 1)
        
        // Release previous content's image attachments and WebKit buffers
        // before loading new content to prevent accumulation across repos.
        textView.textStorage?.setAttributedString(NSAttributedString())
        
        let caskName = ConfigManager.shared.config.repos.first(where: { $0.name == info.name && $0.source == "brew" })?.cask
        
        let baseFontSize = (ConfigManager.shared.config.menuFontSize ?? Constants.menuBaseFontSize) * Constants.menuScale
        let offset = baseFontSize - (13.0 * Constants.menuScale)
        let titleFontSize = (24 * Constants.menuScale) + (offset * 0.5)
        updateSegmentedControlFontSize()
        
        // --- TITLE ---
        let attrString = NSMutableAttributedString(string: info.name)
        if let cask = caskName {
            let space = NSAttributedString(string: "  ")
            let attachment = NSTextAttachment()
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: titleFontSize * 0.85, weight: .bold)
            if let baseImage = NSImage(systemSymbolName: "mug", accessibilityDescription: nil),
               let image = baseImage.withSymbolConfiguration(symbolConfig) {
                let font = NSFont.systemFont(ofSize: titleFontSize, weight: .bold)
                let yOffset = round((font.capHeight - image.size.height) / 2.0)
                attachment.image = image
                attachment.bounds = NSRect(x: 0, y: yOffset, width: image.size.width, height: image.size.height)
            }
            attrString.append(space)
            attrString.append(NSAttributedString(attachment: attachment))
            attrString.append(NSAttributedString(string: " \(cask)"))
        }
        
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.lineBreakMode = .byTruncatingTail
        attrString.addAttribute(.paragraphStyle, value: paragraphStyle, range: NSRange(location: 0, length: attrString.length))
        attrString.addAttribute(.font, value: NSFont.systemFont(ofSize: titleFontSize, weight: .bold), range: NSRange(location: 0, length: attrString.length))
        attrString.addAttribute(.foregroundColor, value: NSColor.labelColor, range: NSRange(location: 0, length: attrString.length))
        titleLabel.attributedStringValue = attrString
        titleLabel.toolTip = info.name
        
        // --- DESCRIPTION (About) ---
        if let configRepo = ConfigManager.shared.config.repos.first(where: { $0.name == info.name }),
           let desc = configRepo.repoDescription,
           !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            descriptionLabel.stringValue = desc
            descriptionLabel.font = .systemFont(ofSize: (13 * Constants.menuScale) + (offset * 0.5), weight: .regular)
            descriptionLabel.isHidden = false
        } else {
            descriptionLabel.stringValue = ""
            descriptionLabel.isHidden = true
        }
        
        let releasesURLString = "https://github.com/\(info.name)/releases"
        repoReleasesURL = URL(string: releasesURLString)
        
        // --- FOOTER TAGS (Omni-Search Visuals) ---
        if let configRepo = ConfigManager.shared.config.repos.first(where: { $0.name == info.name }), let tags = configRepo.tags, !tags.isEmpty {
            tagsFooterView.set(tags: tags)
            tagsFooterView.isHidden = false
            footerBox.isHidden = false
        } else {
            tagsFooterView.set(tags: [])
            tagsFooterView.isHidden = true
            footerBox.isHidden = true
        }
        
        // --- ASSETS CARD ---
        populateAssetsCard(assets: info.assets)
        
        // --- TEXT BODY (Markdown & HTML) ---
        var rawBody: String
        if isLoadingBody && !info.hasNotes {
            rawBody = Translations.get("loading")
        } else if info.hasNotes, let body = info.body {
            rawBody = body
        } else {
            rawBody = Translations.get("noNotes")
        }
        rawBody = rawBody.replacingOccurrences(of: "\r\n", with: "\n")
        
        cancelImageLoading()
        renderNotesBody(bodyText: rawBody, info: info)
    }

    func releaseNotesImages() {
        cancelImageLoading()
        if let storage = textView?.textStorage {
            storage.removeAttribute(.attachment, range: NSRange(location: 0, length: storage.length))
        }
    }

    private func cancelImageLoading() {
        imageLoadTask?.cancel()
        imageLoadTask = nil
    }

    private func renderNotesBody(bodyText: String, info: RepoInfo) {
        var processedText = bodyText
        
        // 1. Convert Markdown image syntax ![alt](url) to HTML <img src="url" alt="alt">
        let mdImagePattern = "!\\[([^\\]]*)\\]\\(([^\\)]+)\\)"
        if let regex = try? NSRegularExpression(pattern: mdImagePattern) {
            let range = NSRange(location: 0, length: processedText.utf16.count)
            processedText = regex.stringByReplacingMatches(in: processedText, options: [], range: range, withTemplate: "<img src=\"$2\" alt=\"$1\">")
        }
        
        // 2. Always convert Markdown to HTML so headings (##), lists (-/*), links, tables, and paragraphs format cleanly in WebKit
        processedText = Utils.convertMarkdownToHTML(processedText, repo: info.name)
        let (html, images) = prepareNotesImages(in: processedText, repo: info.name)
        let baseFontSize = (ConfigManager.shared.config.menuFontSize ?? Constants.menuBaseFontSize) * Constants.menuScale
        let offset = baseFontSize - (13.0 * Constants.menuScale)

        // Add only Mino's static stylesheet after sanitizing the repository content.
        if let htmlData = (Utils.releaseNotesCSS + html).data(using: .utf8) {
            let options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
                .documentType: NSAttributedString.DocumentType.html,
                .characterEncoding: String.Encoding.utf8.rawValue
            ]
            
            do {
                let htmlAttrStr = try NSMutableAttributedString(data: htmlData, options: options, documentAttributes: nil)
                Self.fitImportedTables(in: htmlAttrStr)
                
                htmlAttrStr.enumerateAttribute(.font, in: NSRange(location: 0, length: htmlAttrStr.length), options: .longestEffectiveRangeNotRequired) { value, range, stop in
                    if let font = value as? NSFont {
                        let isBold = font.fontDescriptor.symbolicTraits.contains(.bold)
                        let newFont = NSFont.systemFont(ofSize: (14 * Constants.menuScale) + offset, weight: isBold ? .bold : .regular)
                        htmlAttrStr.addAttribute(.font, value: newFont, range: range)
                    } else {
                        htmlAttrStr.addAttribute(.font, value: NSFont.systemFont(ofSize: (14 * Constants.menuScale) + offset, weight: .regular), range: range)
                    }
                }
                
                htmlAttrStr.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: htmlAttrStr.length), options: []) { value, range, stop in
                    let paragraphStyle = value as? NSParagraphStyle
                    // AppKit stores table cells as text blocks in their paragraph styles.
                    guard paragraphStyle?.textBlocks.isEmpty != false else { return }
                    let bodyStyle = paragraphStyle?.mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
                    bodyStyle.lineSpacing = 3.0
                    bodyStyle.paragraphSpacing = 6.0
                    bodyStyle.paragraphSpacingBefore = 2.0
                    bodyStyle.headIndent = 0
                    bodyStyle.firstLineHeadIndent = 0
                    bodyStyle.tailIndent = 0
                    bodyStyle.textLists = []
                    htmlAttrStr.addAttribute(.paragraphStyle, value: bodyStyle, range: range)
                }
                
                htmlAttrStr.addAttribute(.foregroundColor, value: NSColor.labelColor, range: NSRange(location: 0, length: htmlAttrStr.length))
                
                installNotesImages(images, in: htmlAttrStr)
                if let origin = savedScrollOrigin {
                    textView.enclosingScrollView?.contentView.scroll(to: origin)
                } else {
                    textView.scrollToBeginningOfDocument(nil)
                }
                if let assetsOrigin = savedAssetsScrollOrigin {
                    assetsScrollView.contentView.scroll(to: assetsOrigin)
                }
                textView.window?.invalidateCursorRects(for: textView)
                return
            } catch {
                print("HTML Parsing failed: \(error), falling back to Markdown")
            }
        }
        
        // Markdown Fallback (clean up raw <img ...> tags so raw HTML code is not shown as text)
        var cleanMarkdown = Utils.sanitizeHTML(bodyText)
        if let imgTagRegex = try? NSRegularExpression(pattern: "<img[^>]+>", options: .caseInsensitive) {
            cleanMarkdown = imgTagRegex.stringByReplacingMatches(in: cleanMarkdown, options: [], range: NSRange(location: 0, length: cleanMarkdown.utf16.count), withTemplate: "")
        }
        
        if #available(macOS 12.0, *) {
            do {
                var options = AttributedString.MarkdownParsingOptions()
                options.interpretedSyntax = .inlineOnlyPreservingWhitespace
                let attrStr = try AttributedString(markdown: cleanMarkdown, options: options)
                let nsAttrStr = NSMutableAttributedString(attrStr)
                let bodyStyle = NSMutableParagraphStyle()
                bodyStyle.lineSpacing = 4.0
                bodyStyle.paragraphSpacing = 12.0
                bodyStyle.paragraphSpacingBefore = 8.0
                nsAttrStr.addAttribute(.paragraphStyle, value: bodyStyle, range: NSRange(location: 0, length: nsAttrStr.length))
                nsAttrStr.enumerateAttribute(.font, in: NSRange(location: 0, length: nsAttrStr.length), options: .longestEffectiveRangeNotRequired) { value, range, stop in
                    if value == nil {
                        nsAttrStr.addAttribute(.font, value: NSFont.systemFont(ofSize: 14 + offset, weight: .regular), range: range)
                    }
                }
                nsAttrStr.addAttribute(.foregroundColor, value: NSColor.labelColor, range: NSRange(location: 0, length: nsAttrStr.length))
                textView.textStorage?.setAttributedString(nsAttrStr)
            } catch {
                textView.string = cleanMarkdown
            }
        } else {
            textView.string = cleanMarkdown
        }
        if let origin = savedScrollOrigin {
            textView.enclosingScrollView?.contentView.scroll(to: origin)
        } else {
            textView.scrollToBeginningOfDocument(nil)
        }
        if let assetsOrigin = savedAssetsScrollOrigin {
            assetsScrollView.contentView.scroll(to: assetsOrigin)
        }
        textView.window?.invalidateCursorRects(for: textView)
    }

    static func fitImportedTables(in text: NSAttributedString) {
        var cellsByTable: [ObjectIdentifier: [NSTextTableBlock]] = [:]
        var visitedCells: Set<ObjectIdentifier> = []
        text.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: text.length)) { value, _, _ in
            guard let style = value as? NSParagraphStyle else { return }
            for case let cell as NSTextTableBlock in style.textBlocks {
                if visitedCells.insert(ObjectIdentifier(cell)).inserted {
                    cellsByTable[ObjectIdentifier(cell.table), default: []].append(cell)
                }
            }
        }

        for cells in cellsByTable.values {
            guard let table = cells.first?.table else { continue }
            table.setContentWidth(100, type: .percentage)

            // WebKit can resolve CSS cell widths to points before TextKit sees the text.
            // Recover each table's original proportions, counting row-spanning cells
            // in every row they occupy without expanding their ranges.
            var widthChanges: [Int: (fixed: CGFloat, relative: CGFloat)] = [:]
            for cell in cells where cell.contentWidth.isFinite && cell.contentWidth > 0 {
                let (end, overflow) = cell.startingRow.addingReportingOverflow(cell.rowSpan)
                guard !overflow, end > cell.startingRow else { continue }
                if cell.contentWidthValueType == .absolute {
                    widthChanges[cell.startingRow, default: (0, 0)].fixed += cell.contentWidth
                    widthChanges[end, default: (0, 0)].fixed -= cell.contentWidth
                } else {
                    widthChanges[cell.startingRow, default: (0, 0)].relative += cell.contentWidth
                    widthChanges[end, default: (0, 0)].relative -= cell.contentWidth
                }
            }
            var row: (fixed: CGFloat, relative: CGFloat) = (0, 0)
            var reference = row
            for (_, change) in widthChanges.sorted(by: { $0.key < $1.key }) {
                row.fixed += change.fixed
                row.relative += change.relative
                if row.fixed > reference.fixed || (row.fixed == reference.fixed && row.relative > reference.relative) {
                    reference = row
                }
            }
            guard reference.fixed.isFinite, reference.fixed > 0, reference.relative.isFinite else { continue }
            let share = max(0, 100 - reference.relative) / reference.fixed
            for cell in cells where cell.contentWidthValueType == .absolute && cell.contentWidth.isFinite && cell.contentWidth > 0 {
                cell.setContentWidth(min(100, cell.contentWidth * share), type: .percentage)
            }
        }
    }
    
    private func prepareNotesImages(in html: String, repo: String) -> (String, [NotesImage]) {
        let imageTags = try! NSRegularExpression(pattern: #"<img(?=[\s/>])(?:[^>"']|"[^"]*"|'[^']*')*>"#, options: .caseInsensitive)
        let attributes = try! NSRegularExpression(pattern: #"\s+([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#)
        let markerPrefix = "MINOIMAGE" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let root = URL(string: "https://github.com/\(repo)/raw/HEAD/")
        var markup = html
        var images: [NotesImage] = []

        for match in imageTags.matches(in: html, range: NSRange(html.startIndex..., in: html)).reversed() {
            guard let tagRange = Range(match.range, in: markup) else { continue }
            let tag = String(markup[tagRange])
            var values: [String: String] = [:]
            for attribute in attributes.matches(in: tag, range: NSRange(tag.startIndex..., in: tag)) {
                guard let name = Range(attribute.range(at: 1), in: tag),
                      let value = (2...4).compactMap({ Range(attribute.range(at: $0), in: tag) }).first else { continue }
                values[String(tag[name]).lowercased()] = String(tag[value])
            }
            let source = values["src"]?.replacingOccurrences(of: "&amp;", with: "&") ?? ""
            let alt = values["alt"].map { $0.escapingHTML() } ?? ""
            guard !source.isEmpty,
                  let url = URL(string: source, relativeTo: root)?.absoluteURL,
                  let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
                markup.replaceSubrange(tagRange, with: alt)
                continue
            }
            let width = min(max(Double(values["width"] ?? "") ?? 0, 0), 4096)
            let height = min(max(Double(values["height"] ?? "") ?? 0, 0), 4096)
            let marker = "\(markerPrefix)X\(images.count)Z"
            images.append(NotesImage(url: url.absoluteString, marker: marker,
                                     size: NSSize(width: width.isFinite ? width : 0, height: height.isFinite ? height : 0)))
            // Import stable markers without asking the HTML importer to load external images.
            markup.replaceSubrange(tagRange, with: marker)
        }
        return (markup, images)
    }

    private func installNotesImages(_ images: [NotesImage], in text: NSMutableAttributedString) {
        let source = text.string as NSString
        let placements = images.compactMap { image -> (NotesImage, NSRange)? in
            let range = source.range(of: image.marker)
            return range.location == NSNotFound ? nil : (image, range)
        }.sorted { $0.1.location < $1.1.location }
        var urls: [String] = []
        var slots: [String: [ImageSlot]] = [:]
        var removedCharacters = 0

        for (image, originalRange) in placements {
            let range = NSRange(location: originalRange.location - removedCharacters, length: originalRange.length)
            let slotRange = NSRange(location: range.location, length: 1)
            text.replaceCharacters(in: range, with: "\u{fffc}")
            text.addAttribute(.attachment, value: makeNotesAttachment(image: nil, size: image.size), range: slotRange)
            removedCharacters += originalRange.length - 1
            if slots[image.url] == nil { urls.append(image.url) }
            slots[image.url, default: []].append((slotRange, image.size))
        }

        textView.textStorage?.setAttributedString(text)
        guard !urls.isEmpty else { return }
        let backingScale = max(1, ceil(view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2))
        let displayWidth = max(1, Int(ceil((preferredContentSize.width - 50) * backingScale)))
        let api = GitHubAPI.shared
        let pending = urls.filter { url in
            guard let image = api.getRAMCachedImage(from: url, displayWidth: displayWidth) else { return true }
            updateNotesImages(image, at: slots[url] ?? [])
            return false
        }
        guard !pending.isEmpty else { return }

        let imageSlots = slots
        // Only completion signals cross the task group. NSImage's Sendable conformance
        // is unavailable on macOS 12 and 13.
        let loadImage: @MainActor @Sendable (String) async -> Void = { [weak self] url in
            guard !Task.isCancelled, self != nil,
                  let image = await api.fetchImage(from: url, displayWidth: displayWidth),
                  !Task.isCancelled else { return }
            self?.updateNotesImages(image, at: imageSlots[url] ?? [])
        }

        imageLoadTask = Task { [weak self] in
            await withTaskGroup(of: Void.self) { group in
                var iterator = pending.makeIterator()
                for _ in 0..<min(4, pending.count) {
                    if let url = iterator.next() {
                        group.addTask { await loadImage(url) }
                    }
                }
                for await _ in group {
                    guard !Task.isCancelled, self != nil else {
                        group.cancelAll()
                        break
                    }
                    if let next = iterator.next() {
                        _ = group.addTaskUnlessCancelled { await loadImage(next) }
                    }
                }
            }
        }
    }

    private func makeNotesAttachment(image: NSImage?, size: NSSize) -> ResponsiveImageAttachment {
        let attachment = ResponsiveImageAttachment()
        attachment.image = image
        if size.width > 0, size.height > 0 {
            attachment.bounds = NSRect(origin: .zero, size: size)
        } else if let image, image.size.width > 0, image.size.height > 0 {
            if size.width > 0 {
                attachment.bounds = NSRect(x: 0, y: 0, width: size.width, height: size.width * image.size.height / image.size.width)
            } else if size.height > 0 {
                attachment.bounds = NSRect(x: 0, y: 0, width: size.height * image.size.width / image.size.height, height: size.height)
            }
        }
        return attachment
    }

    private func updateNotesImages(_ image: NSImage, at slots: [ImageSlot]) {
        guard let storage = textView.textStorage else { return }
        storage.beginEditing()
        for slot in slots {
            guard NSMaxRange(slot.range) <= storage.length else { continue }
            storage.addAttribute(.attachment, value: makeNotesAttachment(image: image, size: slot.size), range: slot.range)
        }
        storage.endEditing()
    }

    // MARK: - Assets Card & Downloading
    
    private func getDownloadDirectory() -> URL {
        if let customPath = ConfigManager.shared.config.downloadPath, !customPath.isEmpty {
            let expanded = (customPath as NSString).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                return url
            }
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
    }
    
    private func populateAssetsCard(assets: [ReleaseAsset]?) {
        selectedAssetIndex = nil
        assetsContainerView.subviews.forEach { $0.removeFromSuperview() }
        
        guard let assets = assets, !assets.isEmpty else {
            return
        }
        
        let baseFontSize = (ConfigManager.shared.config.menuFontSize ?? Constants.menuBaseFontSize) * Constants.menuScale
        let offset = baseFontSize - (13.0 * Constants.menuScale)
        
        for (rowIndex, asset) in assets.enumerated() {
            let row = ClickableAssetRow(frame: .zero)
            row.translatesAutoresizingMaskIntoConstraints = false
            assetsContainerView.addArrangedSubview(row)
            
            let rowStack = NSStackView()
            rowStack.orientation = .horizontal
            rowStack.alignment = .centerY
            rowStack.spacing = 10
            rowStack.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
            rowStack.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(rowStack)
            
            NSLayoutConstraint.activate([
                rowStack.topAnchor.constraint(equalTo: row.topAnchor),
                rowStack.bottomAnchor.constraint(equalTo: row.bottomAnchor),
                rowStack.leadingAnchor.constraint(equalTo: row.leadingAnchor),
                rowStack.trailingAnchor.constraint(equalTo: row.trailingAnchor),
                row.widthAnchor.constraint(equalTo: assetsContainerView.widthAnchor, constant: -50)
            ])
            
            // Icon
            let iconView = NSImageView()
            let symbolName: String
            let ext = (asset.name as NSString).pathExtension.lowercased()
            if asset.isSourceArchive {
                symbolName = "doc.zipper"
            } else if ext == "dmg" || ext == "pkg" {
                symbolName = "shippingbox.fill"
            } else if ext == "zip" || ext == "gz" || ext == "tar" {
                symbolName = "doc.zipper"
            } else {
                symbolName = "arrow.down.circle.fill"
            }
            if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
                iconView.image = img
                iconView.contentTintColor = .controlAccentColor
            }
            iconView.translatesAutoresizingMaskIntoConstraints = false
            iconView.widthAnchor.constraint(equalToConstant: 20 * Constants.menuScale).isActive = true
            iconView.heightAnchor.constraint(equalToConstant: 20 * Constants.menuScale).isActive = true
            rowStack.addArrangedSubview(iconView)
            
            // Filename
            let nameLabel = NSTextField(labelWithString: asset.name)
            nameLabel.font = .systemFont(ofSize: (13 * Constants.menuScale) + (offset * 0.5), weight: .medium)
            nameLabel.lineBreakMode = .byTruncatingMiddle
            nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            rowStack.addArrangedSubview(nameLabel)
            
            // Flexible Horizontal Spacer (pushes size and download icon to the far right edge)
            let spacer = NSView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            rowStack.addArrangedSubview(spacer)
            
            // Download Count Indicator (if available from GitHub API)
            if let count = asset.downloadCount {
                let dlBadge = NSStackView()
                dlBadge.orientation = .horizontal
                dlBadge.alignment = .centerY
                dlBadge.spacing = 3.5 * Constants.menuScale
                dlBadge.edgeInsets = NSEdgeInsets(
                    top: 2.5 * Constants.menuScale,
                    left: 6.5 * Constants.menuScale,
                    bottom: 2.5 * Constants.menuScale,
                    right: 6.5 * Constants.menuScale
                )
                dlBadge.wantsLayer = true
                dlBadge.layer?.cornerRadius = 5.0 * Constants.menuScale
                dlBadge.layer?.backgroundColor = NSColor.textColor.withAlphaComponent(0.06).cgColor
                dlBadge.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.25).cgColor
                dlBadge.layer?.borderWidth = 0.5
                
                let dlSymbol = NSImageView()
                let symConfig = NSImage.SymbolConfiguration(pointSize: (9.0 * Constants.menuScale) + (offset * 0.4), weight: .semibold)
                if let img = NSImage(systemSymbolName: "arrow.down", accessibilityDescription: "Downloads")?.withSymbolConfiguration(symConfig) {
                    dlSymbol.image = img
                    dlSymbol.contentTintColor = .secondaryLabelColor
                }
                dlSymbol.translatesAutoresizingMaskIntoConstraints = false
                dlBadge.addArrangedSubview(dlSymbol)
                
                let countLabel = NSTextField(labelWithString: Utils.formatDownloadCount(count))
                countLabel.font = .systemFont(ofSize: (11.0 * Constants.menuScale) + (offset * 0.5), weight: .medium)
                countLabel.textColor = .secondaryLabelColor
                dlBadge.addArrangedSubview(countLabel)
                
                let exact = NumberFormatter.localizedString(from: NSNumber(value: count), number: .decimal)
                dlBadge.toolTip = "\(exact) \(Translations.get("downloads"))"
                dlBadge.setContentHuggingPriority(.required, for: .horizontal)
                dlBadge.setContentCompressionResistancePriority(.required, for: .horizontal)
                dlBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 50 * Constants.menuScale).isActive = true
                rowStack.addArrangedSubview(dlBadge)
                
                // Visual breathing gap between badge and size column
                let gapSpacer = NSView()
                gapSpacer.translatesAutoresizingMaskIntoConstraints = false
                gapSpacer.widthAnchor.constraint(equalToConstant: 6 * Constants.menuScale).isActive = true
                rowStack.addArrangedSubview(gapSpacer)
            }
            
            // Size Label
            let sizeText: String
            if let s = asset.size, s > 0 {
                sizeText = ByteCountFormatter.string(fromByteCount: s, countStyle: .file)
            } else if asset.isSourceArchive {
                sizeText = "Source"
            } else {
                sizeText = ""
            }
            let sizeLabel = NSTextField(labelWithString: sizeText)
            sizeLabel.font = .systemFont(ofSize: (12 * Constants.menuScale) + (offset * 0.5), weight: .regular)
            sizeLabel.textColor = .secondaryLabelColor
            sizeLabel.alignment = .right
            sizeLabel.setContentHuggingPriority(.required, for: .horizontal)
            sizeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            sizeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 68 * Constants.menuScale).isActive = true
            rowStack.addArrangedSubview(sizeLabel)
            
            // Download Arrow Icon
            let dlIcon = NSImageView()
            if let img = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil) {
                dlIcon.image = img
                dlIcon.contentTintColor = .secondaryLabelColor
            }
            dlIcon.translatesAutoresizingMaskIntoConstraints = false
            dlIcon.widthAnchor.constraint(equalToConstant: 16 * Constants.menuScale).isActive = true
            dlIcon.heightAnchor.constraint(equalToConstant: 16 * Constants.menuScale).isActive = true
            dlIcon.setContentHuggingPriority(.required, for: .horizontal)
            rowStack.addArrangedSubview(dlIcon)
            
            let assetToDownload = asset
            row.onClick = { [weak self] in
                self?.selectAsset(at: rowIndex)
                self?.downloadAssetClicked(assetToDownload)
            }
        }
    }
    
    private func downloadAssetClicked(_ asset: ReleaseAsset) {
        let destDir = getDownloadDirectory()
        
        var fileName = asset.name
        if asset.isSourceArchive {
            let repoClean = (currentRepoName ?? "source").replacingOccurrences(of: "/", with: "-")
            let ext = asset.name.contains("zip") ? "zip" : "tar.gz"
            fileName = "\(repoClean)-source.\(ext)"
        }
        
        // Strict filename sanitization: prevents path traversal, control characters, and reserved names
        fileName = Utils.sanitizeFileName(fileName)
        
        // Atomic reservation: avoid overwriting existing files and prevent concurrent download collisions
        let destURL = Self.reserveDestination(for: fileName, in: destDir)
        fileName = destURL.lastPathComponent
        let downloadId = UUID().uuidString
        
        let startTime = Date()
        var lastUIUpdate = Date.distantPast
        
        let downloadTask = Task {
            do {
                let computedSHA = try await GitHubAPI.shared.downloadAsset(urlString: asset.downloadURL, destinationURL: destURL, expectedSHA256: asset.expectedSHA256) { received, total in
                    let now = Date()
                    let sinceLastUI = now.timeIntervalSince(lastUIUpdate)
                    let isFinished = total > 0 && received >= total
                    
                    guard sinceLastUI >= 0.15 || isFinished else { return }
                    lastUIUpdate = now
                    
                    let elapsed = now.timeIntervalSince(startTime)
                    let progressRatio = total > 0 ? Double(received) / Double(total) : 0.0
                    let receivedStr = self.formatBytes(received)
                    
                    var status: String
                    var details: String
                    if total > 0 {
                        let totalStr = self.formatBytes(total)
                        let speedBps = elapsed > 0 ? Double(received) / elapsed : 0
                        let speedStr = self.formatBytes(Int64(speedBps))
                        let percent = Int(progressRatio * 100)
                        
                        var etaStr = ""
                        if speedBps > 1024 && received < total {
                            let remainingSecs = Int(Double(total - received) / speedBps)
                            if remainingSecs < 60 {
                                etaStr = "  ·  ~\(remainingSecs)s"
                            } else {
                                let mins = remainingSecs / 60
                                let secs = remainingSecs % 60
                                etaStr = "  ·  ~\(mins)m \(secs)s"
                            }
                        }
                        
                        status = "\(percent)%  ·  \(speedStr)/s\(etaStr)"
                        details = "\(receivedStr) / \(totalStr)"
                    } else {
                        status = receivedStr
                        details = ""
                    }
                    
                    Task { @MainActor in
                        HUDPanel.shared.updateDownloadProgress(id: downloadId, status: status, details: details, progress: progressRatio)
                    }
                }
                
                await MainActor.run {
                    self.activeDownloadTasks[downloadId] = nil
                    Self.releaseDestination(destURL)
                    let finalSize = (try? destURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize.map { Int64($0) } ?? asset.size ?? 0
                    let sizeStr = self.formatBytes(finalSize)
                    let compText = Translations.get("downloadSuccess")
                    let subtitle = (sizeStr.isEmpty || sizeStr == "0 bytes")
                        ? compText
                        : "\(sizeStr) • \(compText)"
                    let shaBadge = !computedSHA.isEmpty ? "SHA-256: \(computedSHA.prefix(8))..." : nil
                    
                    HUDPanel.shared.showDownloadCompletion(id: downloadId, title: fileName, subtitle: subtitle, sha: shaBadge, destinationURL: destURL)
                }
            } catch {
                let wasCancelled = Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled
                await MainActor.run {
                    self.activeDownloadTasks[downloadId] = nil
                    Self.releaseDestination(destURL)
                    if wasCancelled {
                        HUDPanel.shared.showCancellation(id: downloadId, title: fileName, subtitle: Translations.get("downloadCancelled"), duration: 2.5)
                        return
                    }
                    let failTitle = Translations.get("downloadFailed").format(with: ["filename": fileName])
                    HUDPanel.shared.showCompletion(id: downloadId, title: failTitle, subtitle: error.localizedDescription, isSuccess: false)
                }
            }
        }
        self.activeDownloadTasks[downloadId] = downloadTask
        
        HUDPanel.shared.showDownloadProgress(id: downloadId, title: fileName, status: "...", details: "", progress: 0.0, onCancel: {
            downloadTask.cancel()
        })
    }
    
    /// Formats bytes with fixed 2-decimal precision to avoid text width jumps (e.g. "12.50 MB" not "12.5 MB").
    private func formatBytes(_ bytes: Int64) -> String {
        let b = Double(bytes)
        if b >= 1_000_000_000 {
            return String(format: "%.2f GB", b / 1_000_000_000)
        } else if b >= 1_000_000 {
            return String(format: "%.2f MB", b / 1_000_000)
        } else if b >= 1_000 {
            return String(format: "%.0f KB", b / 1_000)
        } else {
            return "\(bytes) bytes"
        }
    }
    
    // MARK: - Atomic Destination Reservation
    
    private static var reservedDestinations = Set<String>()
    private static let destinationLock = NSLock()
    
    /// Atomically chooses and reserves a unique destination URL to prevent concurrent task collisions.
    static func reserveDestination(for fileName: String, in directory: URL) -> URL {
        destinationLock.lock()
        defer { destinationLock.unlock() }
        
        let name = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        
        var candidate = directory.appendingPathComponent(fileName)
        var counter = 1
        while FileManager.default.fileExists(atPath: candidate.path) || reservedDestinations.contains(candidate.path) {
            if ext.isEmpty {
                candidate = directory.appendingPathComponent("\(name) (\(counter))")
            } else {
                candidate = directory.appendingPathComponent("\(name) (\(counter)).\(ext)")
            }
            counter += 1
        }
        reservedDestinations.insert(candidate.path)
        return candidate
    }
    
    static func releaseDestination(_ url: URL) {
        destinationLock.lock()
        defer { destinationLock.unlock() }
        reservedDestinations.remove(url.path)
    }
    
    /// Returns a unique file URL, appending " (1)", " (2)" etc. if the file already exists.
    private func uniqueDestination(for fileName: String, in directory: URL) -> URL {
        return Self.reserveDestination(for: fileName, in: directory)
    }
    
    // MARK: - Smart Matching Release Assets
    
    func findMatchingReleaseAsset(for url: URL) -> ReleaseAsset? {
        return ReleaseNotesViewController.findMatchingReleaseAsset(for: url, in: currentAssets, currentRepoName: currentRepoName)
    }
    
    private static func extractRepoName(from url: URL) -> String? {
        let components = url.pathComponents
        if let releasesIdx = components.firstIndex(where: { $0.caseInsensitiveCompare("releases") == .orderedSame }), releasesIdx > 1 {
            return components[releasesIdx - 1].lowercased()
        }
        return nil
    }
    
    static func findMatchingReleaseAsset(for url: URL, in assets: [ReleaseAsset]?, currentRepoName: String? = nil) -> ReleaseAsset? {
        guard let assets = assets, !assets.isEmpty else { return nil }
        
        let targetNorm = (url.standardized.absoluteString.removingPercentEncoding ?? url.standardized.absoluteString).lowercased()
        let targetPath = (url.standardized.path.removingPercentEncoding ?? url.standardized.path).lowercased()
        let targetFileName = (url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent).lowercased()
        
        let host = url.host?.lowercased()
        let isTrustedHost = GitHubAPI.isTrustedGitHubHost(host)
        
        // Extract repo short name (e.g. "rclone-ui" from "rclone-ui/rclone-ui" or "rclone/rclone-ui")
        let repoShortName = currentRepoName?.components(separatedBy: "/").last?.lowercased()
        
        for asset in assets {
            guard let assetURL = URL(string: asset.downloadURL)?.standardized else { continue }
            let assetNorm = (assetURL.absoluteString.removingPercentEncoding ?? assetURL.absoluteString).lowercased()
            let assetPath = (assetURL.path.removingPercentEncoding ?? assetURL.path).lowercased()
            let assetFileName = asset.name.lowercased()
            
            // 1. Exact URL match (case-insensitive, percent-decoded)
            if assetNorm == targetNorm {
                return asset
            }
            
            // 2. Exact Path match on trusted GitHub host
            if isTrustedHost, let assetHost = assetURL.host?.lowercased(), GitHubAPI.isTrustedGitHubHost(assetHost) {
                if assetPath == targetPath {
                    return asset
                }
            }
            
            // 3. GitHub release download match:
            // Handles repo transfers/renames (e.g. rclone-ui -> rclone) and /releases/latest/download/ endpoints.
            if isTrustedHost {
                let isReleaseDownload = targetPath.contains("/releases/download/") || targetPath.contains("/releases/latest/download/")
                if isReleaseDownload && targetFileName == assetFileName {
                    let targetRepo = extractRepoName(from: url)
                    let assetRepo = extractRepoName(from: assetURL)
                    let currentRepo = repoShortName
                    
                    if let targetRepo = targetRepo {
                        if targetRepo == assetRepo || (currentRepo != nil && targetRepo == currentRepo) {
                            return asset
                        }
                    }
                }
            }
        }
        
        return nil
    }
    
    // MARK: - NSTextViewDelegate
    
    func textView(_ view: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        var targetURL: URL? = nil
        if let url = link as? URL {
            targetURL = url
        } else if let urlStr = link as? String {
            targetURL = URL(string: urlStr)
        }
        
        if let url = targetURL {
            let scheme = url.scheme?.lowercased() ?? ""
            guard scheme == "https" || scheme == "http" || scheme == "mailto" else {
                print("⚠️ [ReleaseNotes] Blocked opening link with untrusted scheme: \(scheme)")
                return false
            }
            
            // Smart Matching: If this link points to an official release asset of this repository,
            // trigger the native verified download engine WITHOUT closing the popover!
            if let matchedAsset = findMatchingReleaseAsset(for: url) {
                downloadAssetClicked(matchedAsset)
                return true
            }
            
            if let popover = (NSApp.delegate as? AppDelegate)?.releaseNotesPopover {
                popover.close()
            }
            NSWorkspace.shared.open(url)
            return true
        }
        return false
    }
    
    override func cancelOperation(_ sender: Any?) {
        if let popover = (NSApp.delegate as? AppDelegate)?.releaseNotesPopover {
            popover.close()
        }
    }
    
    private var presentationLimit: NSSize?

    func setPresentationLimit(_ limit: NSSize?) {
        presentationLimit = limit
        if isViewLoaded { syncScaleGeometry() }
    }

    private func syncScaleGeometry() {
        let size = NSSize(
            width: min(Constants.notesWindowWidth, presentationLimit?.width ?? .infinity),
            height: min(Constants.notesWindowHeight, presentationLimit?.height ?? .infinity)
        )
        viewWidthConstraint?.constant = size.width
        descriptionLabel?.preferredMaxLayoutWidth = max(1, size.width - (76 * Constants.menuScale))
        // Keep file metadata available when the Notes column is too narrow for an asset row.
        let assetRowWidth = ceil(350 * Constants.menuScale)
        assetsMinimumWidth?.constant = assetRowWidth
        let legacyScrollerWidth = assetsScrollView.scrollerStyle == .legacy
            ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
        assetsScrollView.hasHorizontalScroller = size.width - legacyScrollerWidth < assetRowWidth
        preferredContentSize = size
    }

    func updateLayoutForScaleChange() {
        syncScaleGeometry()
        updateSegmentedControlFontSize()
        if let currentRepo = currentRepoName, let info = (NSApp.delegate as? AppDelegate)?.repoCache[currentRepo] {
            loadNotes(for: info, preserveState: true)
        }
    }
    
    var sheenParticipants: [(view: NSView, sweep: (_ delay: TimeInterval, _ duration: TimeInterval, _ startX: CGFloat, _ endX: CGFloat) -> Void)] {
        guard isViewLoaded else { return [] }
        var targets: [(view: NSView, sweep: (_ delay: TimeInterval, _ duration: TimeInterval, _ startX: CGFloat, _ endX: CGFloat) -> Void)] = []
        if let headerBox, !headerBox.isHidden {
            let targetView = headerBox.contentView ?? headerBox
            targets.append((targetView, { [weak self] delay, duration, startX, endX in
                self?.headerSheenOverlay.sweep(delay: delay, duration: duration, startX: startX, endX: endX)
            }))
        }
        if let footerBox, !footerBox.isHidden {
            let targetView = footerBox.contentView ?? footerBox
            targets.append((targetView, { [weak self] delay, duration, startX, endX in
                self?.footerSheenOverlay.sweep(delay: delay, duration: duration, startX: startX, endX: endX)
            }))
        }
        return targets
    }

    /// Sweeps a liquid-crystal reflection band across the Release Notes header and visible tags cards.
    func sweepSheen(delay: TimeInterval, duration: TimeInterval, startX: CGFloat, endX: CGFloat) {
        headerSheenOverlay.sweep(delay: delay, duration: duration, startX: startX, endX: endX)
        if let footerBox, !footerBox.isHidden {
            footerSheenOverlay.sweep(delay: delay, duration: duration, startX: startX, endX: endX)
        }
    }
}

/// Custom NSTextView subclass providing asymmetrical left/right insets to achieve
/// perfect text symmetry while keeping the vertical scrollbar flush against the right window edge.
class ReleaseNotesTextView: NSTextView {
    weak var viewController: ReleaseNotesViewController?
    
    /// Suppress context menu cleanly at the view level so right-clicking doesn't prevent closing on outside clicks
    override func menu(for event: NSEvent) -> NSMenu? {
        return nil
    }
    
    override func cancelOperation(_ sender: Any?) {
        if let popover = (NSApp.delegate as? AppDelegate)?.releaseNotesPopover {
            popover.close()
        }
    }
    
    override func keyDown(with event: NSEvent) {
        if let vc = viewController, vc.handleKeyDown(with: event) {
            return
        }
        if let appDelegate = NSApp.delegate as? AppDelegate, appDelegate.handleGlobalShortcuts(with: event) {
            return
        }
        super.keyDown(with: event)
    }
    
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let vc = viewController, vc.handleKeyDown(with: event) {
            return true
        }
        if let appDelegate = NSApp.delegate as? AppDelegate, appDelegate.handleGlobalShortcuts(with: event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
    
    /// Shifts the text container origin to the right by half the scroller width
    /// so that text, images, and tables appear visually centered between the
    /// header/footer cards, regardless of the scroller style (overlay or legacy).
    override var textContainerOrigin: NSPoint {
        var origin = super.textContainerOrigin
        if let scroller = enclosingScrollView?.verticalScroller {
            origin.x += scroller.frame.width / 2.0
        }
        return origin
    }
}

// MARK: - WrappingTagsView
class WrappingTagsView: NSView {
    var onTagSelected: ((String) -> Void)?
    private var cachedHeight: CGFloat = 0.0
    private var lastWidth: CGFloat = 0.0
    
    func set(tags: [String]) {
        subviews.forEach { $0.removeFromSuperview() }
        let baseFontSize = (ConfigManager.shared.config.menuFontSize ?? Constants.menuBaseFontSize) * Constants.menuScale
        let offset = baseFontSize - (13.0 * Constants.menuScale)
        for tag in tags {
            let pillNode = ClickableTagPill(labelWithString: "  #\(tag)  ")
            pillNode.font = .systemFont(ofSize: (11 * Constants.menuScale) + offset, weight: .medium)
            pillNode.drawsBackground = true
            pillNode.isBordered = false
            pillNode.alignment = .center
            pillNode.sizeToFit()
            
            var f = pillNode.frame
            f.size.height = max(f.height, 20 * Constants.menuScale)
            pillNode.frame = f
            
            let click = NSClickGestureRecognizer(target: self, action: #selector(tagClicked(_:)))
            pillNode.addGestureRecognizer(click)
            pillNode.identifier = NSUserInterfaceItemIdentifier(tag)
            
            addSubview(pillNode)
        }
        needsLayout = true
    }
    
    @objc private func tagClicked(_ sender: NSClickGestureRecognizer) {
        if let tag = sender.view?.identifier?.rawValue {
            onTagSelected?(tag)
        }
    }
    
    override var isFlipped: Bool { return true }
    
    override func layout() {
        super.layout()
        
        let availableWidth = bounds.width
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        
        var rows: [[NSView]] = []
        var currentRow: [NSView] = []
        
        for view in subviews {
            let bWidth = view.frame.width
            if currentX + bWidth > availableWidth && currentX > 0 {
                rows.append(currentRow)
                currentRow = [view]
                currentX = bWidth + 6.0
            } else {
                currentRow.append(view)
                currentX += bWidth + 6.0
            }
        }
        if !currentRow.isEmpty {
            rows.append(currentRow)
        }
        
        for row in rows {
            let rowWidth = row.reduce(0.0) { $0 + $1.frame.width } + CGFloat(max(0, row.count - 1)) * 6.0
            let startX = max(0, (availableWidth - rowWidth) / 2)
            
            var xOffset = startX
            var maxVal: CGFloat = 0
            for view in row {
                view.setFrameOrigin(NSPoint(x: xOffset, y: currentY))
                xOffset += view.frame.width + 6.0
                maxVal = max(maxVal, view.frame.height)
            }
            currentY += maxVal + 6.0
        }
        
        let newHeight = subviews.isEmpty ? 0 : currentY - 6.0
        if newHeight != cachedHeight {
            cachedHeight = newHeight
            invalidateIntrinsicContentSize()
        }
    }
    
    override var intrinsicContentSize: NSSize {
        if subviews.isEmpty { return .zero }
        return NSSize(width: NSView.noIntrinsicMetric, height: cachedHeight > 0 ? cachedHeight : 20.0)
    }
}
