import Cocoa

/// Manages repository lifecycle: add, delete, install, and navigation actions.
@MainActor
class RepoCoordinator {
    
    weak var delegate: AppDelegate?
    
    // MARK: - Single Repo Refresh Tracking & Race Condition Protection
    private(set) var activeSingleRefreshes = Set<String>()
    private(set) var recentlyRefreshedRepos = [String: Date]()
    
    func isSingleRefreshing(repo: String) -> Bool {
        return activeSingleRefreshes.contains(repo)
    }
    
    func wasRecentlyRefreshed(repo: String, within seconds: TimeInterval = 60) -> Bool {
        if let timestamp = recentlyRefreshedRepos[repo], Date().timeIntervalSince(timestamp) < seconds {
            return true
        }
        return false
    }
    
    init(delegate: AppDelegate) {
        self.delegate = delegate
    }
    
    // MARK: - Delete
    
    /// Cleans up all cached data and config for a given repository upon deletion.
    private func cleanupRepoData(repoName: String) {
        guard let delegate = delegate else { return }
        ConfigManager.shared.modifyConfig { cfg in
            cfg.repos.removeAll { $0.name == repoName }
        }
        delegate.repoCache.removeValue(forKey: repoName)
        
        var seenVersions = UserDefaults.standard.dictionary(forKey: "LastSeenVersions") as? [String: String] ?? [:]
        seenVersions.removeValue(forKey: repoName)
        UserDefaults.standard.set(seenVersions, forKey: "LastSeenVersions")
        
        var notifiedVersions = UserDefaults.standard.dictionary(forKey: "LastNotifiedVersions") as? [String: String] ?? [:]
        notifiedVersions.removeValue(forKey: repoName)
        UserDefaults.standard.set(notifiedVersions, forKey: "LastNotifiedVersions")
        
        GitHubAPI.shared.setETag(nil, for: repoName)
        GitHubAPI.shared.setETag(nil, for: "\(repoName):commits")
        
        if let vc = delegate.releaseNotesPopover?.contentViewController as? ReleaseNotesViewController, vc.currentRepoName == repoName {
            delegate.releaseNotesPopover?.close()
        }
        
        ConfigManager.shared.saveCache(repoCache: delegate.repoCache, etags: GitHubAPI.shared.allETags())
        delegate.updatePopularTagsCache()
    }
    
    /// Inline delete: called after the user confirmed via the in-menu two-click flow.
    /// Skips the modal NSAlert and removes only the affected menu item (no full rebuild).
    func deleteRepoInline(repoName: String) {
        guard let delegate = delegate else { return }
        
        // Snapshot before deletion for CMD+Z undo
        if let index = ConfigManager.shared.config.repos.firstIndex(where: { $0.name == repoName }) {
            delegate.lastDeletedRepo = (
                config: ConfigManager.shared.config.repos[index],
                index: index,
                cache: delegate.repoCache[repoName]
            )
        }
        
        cleanupRepoData(repoName: repoName)
        
        // Full rebuild is safer to ensure all layout constraints and scroll heights are updated.
        delegate.rebuildMenu(preserveScroll: true)
        
        delegate.animateStatusIcon(with: .replaceWithSlash)
    }
    
    func undoLastDelete() {
        guard let delegate = delegate,
              let last = delegate.lastDeletedRepo else { return }
        
        delegate.lastDeletedRepo = nil
        
        // Prevent duplicate if the user manually added the repo back before hitting CMD+Z (case-insensitive check)
        if ConfigManager.shared.config.repos.contains(where: { $0.name.lowercased() == last.config.name.lowercased() }) {
            return
        }
        
        // Re-insert at original position atomically under lock
        ConfigManager.shared.modifyConfig { cfg in
            let insertIndex = min(last.index, cfg.repos.count)
            cfg.repos.insert(last.config, at: insertIndex)
        }
        
        // Restore cache if available
        if let cache = last.cache {
            delegate.repoCache[last.config.name] = cache
        }
        
        delegate.updatePopularTagsCache()
        delegate.rebuildMenu(preserveScroll: true)
        ConfigManager.shared.saveCache(repoCache: delegate.repoCache, etags: GitHubAPI.shared.allETags())
        delegate.animateStatusIcon(with: .rotate)
    }
    
    // MARK: - Navigation
    
    @objc func handleOpenRepo(for repoName: String) {
        guard delegate != nil else { return }
        
        
        if let url = URL(string: "https://github.com/\(repoName)") {
            NSWorkspace.shared.open(url)
        }
    }
    
    @objc func handleOpenReleases(for repoName: String) {
        guard delegate != nil else { return }
        
        
        if let url = URL(string: "https://github.com/\(repoName)/releases") {
            NSWorkspace.shared.open(url)
        }
    }
    
    @objc func handleShowNotes(for repoName: String, relativeTo view: NSView) {
        guard let delegate = delegate else { return }
        
        if let popover = delegate.releaseNotesPopover,
           popover.isShown {
            let vc = popover.contentViewController as? ReleaseNotesViewController
            if vc?.currentRepoName == repoName && view != delegate.statusItem?.button {
                popover.close()
                // Purge WebKit's internal URL cache that accumulates when parsing
                // HTML release notes via NSAttributedString(data:options:documentType:.html)
                URLCache.shared.removeAllCachedResponses()
                return
            }
            popover.close()
        }
        
        let info = delegate.repoCache[repoName] ?? RepoInfo(name: repoName, error: nil)
        
        if delegate.releaseNotesPopover == nil {
            let popover = NSPopover()
            popover.contentViewController = ReleaseNotesViewController()
            popover.behavior = .transient
            popover.animates = Constants.popoverAnimates
            popover.delegate = delegate
            delegate.releaseNotesPopover = popover
        }
        
        guard let popover = delegate.releaseNotesPopover,
              let vc = popover.contentViewController as? ReleaseNotesViewController else { return }
        
        let placement = delegate.prepareReleaseNotes(vc, relativeTo: view)
        _ = vc.view
        
        // Show notes popover
        vc.loadNotes(for: info, isLoadingBody: !info.hasNotes && info.error == nil)
        popover.contentSize = vc.preferredContentSize
        popover.show(relativeTo: placement.view.bounds, of: placement.view, preferredEdge: placement.edge)
        popover.contentViewController?.view.window?.acceptsMouseMovedEvents = true
        popover.contentViewController?.view.window?.makeKey()
        
        fetchNotesDetails(for: info, in: vc, popover: popover)
    }

    private func fetchNotesDetails(for info: RepoInfo, in vc: ReleaseNotesViewController, popover: NSPopover) {
        let hasMissingDownloads = info.assets?.contains { !$0.isSourceArchive && $0.downloadCount == nil } ?? true
        guard !info.hasNotes || hasMissingDownloads else { return }
        let repoName = info.name
        Task { [weak delegate, weak vc, weak popover] in
            let details = await GitHubAPI.shared.fetchReleaseDetails(repo: repoName, version: info.version)
            guard let delegate, let vc, popover?.isShown == true, vc.currentRepoName == repoName else { return }
            var updatedInfo = delegate.repoCache[repoName] ?? info
            guard updatedInfo.version == info.version else { return }

            if let freshBody = details.body, !freshBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                updatedInfo.body = freshBody
            }
            if let freshAssets = details.assets, !freshAssets.isEmpty {
                updatedInfo.assets = freshAssets
            }
            if updatedInfo != delegate.repoCache[repoName] {
                delegate.repoCache[repoName] = updatedInfo
                ConfigManager.shared.saveCache(repoCache: delegate.repoCache, etags: GitHubAPI.shared.allETags())
            }
            vc.loadNotes(for: updatedInfo, preserveState: true)
        }
    }

    // MARK: - Install
    
    @objc func handleInstallBrewCask(for caskName: String) {
        guard let delegate = delegate else { return }
        
        let taskID = UUID().uuidString
        let request = HomebrewManager.InstallRequest()
        let brewImage = NSImage(systemSymbolName: "mug", accessibilityDescription: nil)
        HUDPanel.shared.showProgress(id: taskID, title: caskName,
                                     subtitle: Translations.get("installQueued"), image: brewImage,
                                     progress: -1, onCancel: {
            guard request.cancelIfPending() else { return }
            HUDPanel.shared.showCancellation(id: taskID, title: caskName,
                                             subtitle: Translations.get("installCancelled"))
        })

        let installation = HomebrewManager.shared.enqueueInstall(cask: caskName, request: request) {
            let subtitle = Translations.get("installingMsg").format(with: ["cask_name": caskName])
            HUDPanel.shared.showProgress(id: taskID, title: caskName, subtitle: subtitle, image: brewImage)
        }
        Task { [weak delegate] in
            guard let result = await installation.value, let delegate = delegate else { return }
            
            if result.success {
                let msgId = result.message == "alreadyInstalled" ? "alreadyInstalled" : "installComplete"
                let subtitle = Translations.get(msgId).format(with: ["cask_name": caskName])
                await MainActor.run {
                    HUDPanel.shared.showCompletion(id: taskID, title: caskName, subtitle: subtitle, isSuccess: true)
                }
                
                // Reveal in Finder
                self.revealCaskInFinder(caskName: caskName)
            } else if result.message == "requires_sudo" {
                // Aborted because Homebrew asked for a password
                DispatchQueue.main.async {
                    delegate.animateStatusIcon(with: .wiggle)
                    HUDPanel.shared.removeTask(id: taskID)
                    let alert = NSAlert()
                    alert.messageText = Translations.get("sudoRequiredTitle")
                    alert.informativeText = Translations.get("sudoRequiredDesc").format(with: ["cask_name": caskName])
                    alert.alertStyle = .warning
                    alert.addButton(withTitle: "OK")
                    NSApp.activate(ignoringOtherApps: true)
                    alert.runModal()
                }
            } else {
                let lowerMsg = result.message.lowercased()
                let isDownloadError = lowerMsg.contains("download failed") || 
                                    lowerMsg.contains("returned error: 404") || 
                                    lowerMsg.contains("returned error: 503")
                
                if isDownloadError {
                    await MainActor.run {
                        HUDPanel.shared.showCompletion(id: taskID, title: caskName, subtitle: Translations.get("brewDownloadErrorMsg"), isSuccess: false)
                    }
                } else {
                    let subtitle = Translations.get("installFailed").format(with: ["cask_name": caskName])
                    await MainActor.run {
                        HUDPanel.shared.showCompletion(id: taskID, title: caskName, subtitle: subtitle, isSuccess: false)
                    }
                }
            }
        }
    }
    
    func revealCaskInFinder(caskName: String) {
        Task {
            if let jsonOutput = await HomebrewManager.shared.infoForCask(cask: caskName),
               let data = jsonOutput.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let casks = json["casks"] as? [[String: Any]],
               let firstCask = casks.first,
               let artifacts = firstCask["artifacts"] as? [[String: Any]] {
                
                for artifact in artifacts {
                    if let appArray = artifact["app"] as? [String], let appName = appArray.first {
                        let appPath = "/Applications/\(appName)"
                        NSWorkspace.shared.selectFile(appPath, inFileViewerRootedAtPath: "/Applications")
                        return
                    } else if let appName = artifact["app"] as? String {
                        let appPath = "/Applications/\(appName)"
                        NSWorkspace.shared.selectFile(appPath, inFileViewerRootedAtPath: "/Applications")
                        return
                    }
                }
            }
        }
    }
    
    // MARK: - Add Repo
    
    @objc func openAddRepoDialog(_ sender: Any) {
        guard let delegate = delegate else { return }
        
        // Always recreate for a 100% fresh state, avoiding any AppKit caching of the input field's internal editor
        let popover = NSPopover()
        let vc = AddRepoViewController()
        popover.contentViewController = vc
        popover.behavior = .applicationDefined 
        popover.animates = Constants.popoverAnimates
        popover.delegate = delegate
        delegate.addRepoPopover = popover
        
        vc.completionHandler = { [weak delegate] repoName, source, cask, completion in
            guard let delegate = delegate else { return }
            
            if let repo = repoName {
                delegate.quickAddingRepo = repo
            }
            
            Task {
                var success = false
                if let repo = repoName, source == "manual" {
                    success = await delegate.repoCoordinator.addRepoSmart(repoName: repo)
                } else if source == "brew", let caskName = cask {
                    success = await delegate.repoCoordinator.processBrewSelection(caskName: caskName)
                }
                
                await MainActor.run {
                    delegate.quickAddingRepo = nil
                    delegate.refreshQuickAddState()
                    completion(success)
                }
            }
        }
        
        delegate.hideInformationalWindows(except: delegate.addRepoPopover)
        delegate.bringToFront()
        
        if let popover = delegate.addRepoPopover, let vc = popover.contentViewController as? AddRepoViewController {
            if popover.isShown {
                popover.close()
            } else if let btn = delegate.statusItem.button {
                delegate.sizeAccessoryPopover(popover, relativeTo: btn)
                popover.show(relativeTo: btn.bounds, of: btn, preferredEdge: .minY)
                // Focus slightly delayed for NSPopover reliability
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    guard popover.isShown else { return }
                    popover.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
                    vc.focusInput()
                }
            }
        }
    }
    
    func addRepoSmart(repoName: String) async -> Bool {
        // 1. Handle explicit brew: prefix if user still uses it
        if repoName.lowercased().hasPrefix("brew:") {
            let caskName = repoName.replacingOccurrences(of: "brew:", with: "", options: [.caseInsensitive])
            return await processBrewSelection(caskName: caskName)
        }
        
        // 2. Distinguish between GitHub (owner/repo) and potential Cask (name)
        let parts = repoName.split(separator: "/")
        if parts.count == 2 {
            // Standard GitHub pattern
            if HomebrewManager.shared.brewPath == nil {
                return await addRepo(repoName: repoName, source: "manual")
            }
            
            if ConfigManager.shared.config.repos.contains(where: { $0.name.lowercased() == repoName.lowercased() }) {
                return await addRepo(repoName: repoName, source: "manual")
            }
            
            if let cask = await HomebrewManager.shared.findCaskForRepo(repoName: repoName) {
                return await addRepo(repoName: repoName, source: "brew", cask: cask)
            } else {
                return await addRepo(repoName: repoName, source: "manual")
            }
        } else {
            // No slash? Treat as a potential Homebrew Cask name
            if HomebrewManager.shared.brewPath != nil {
                return await processBrewSelection(caskName: repoName)
            } else {
                // If no brew, we can't do anything with a single name
                await MainActor.run {
                    HUDPanel.shared.showCompletion(title: Translations.get("error"), subtitle: Translations.get("repoNotFound"), isSuccess: false)
                    delegate?.animateStatusIcon(with: .wiggle)
                }
                return false
            }
        }
    }
    
    func addRepo(repoName: String, source: String, cask: String? = nil) async -> Bool {
        guard let delegate = delegate else { return false }
        
        if ConfigManager.shared.config.repos.contains(where: { $0.name.lowercased() == repoName.lowercased() }) {
            if let index = ConfigManager.shared.config.repos.firstIndex(where: { $0.name.lowercased() == repoName.lowercased() }) {
                if ConfigManager.shared.config.repos[index].source == "manual" && source == "brew" {
                    ConfigManager.shared.modifyConfig { cfg in
                        if index < cfg.repos.count {
                            cfg.repos[index].source = "brew"
                            cfg.repos[index].cask = cask
                        }
                    }
                    await MainActor.run {
                        delegate.rebuildMenu()
                        delegate.animateStatusIcon(with: .bounce)
                    }
                    return true
                } else {
                    await MainActor.run {
                        HUDPanel.shared.showCompletion(title: Translations.get("error"), subtitle: Translations.get("repoExists"), isSuccess: false)
                        delegate.animateStatusIcon(with: .wiggle)
                    }
                    return false
                }
            }
            return false
        }
        
        GitHubAPI.shared.setETag(nil, for: repoName)
        GitHubAPI.shared.setETag(nil, for: "\(repoName):commits")
        let info = await GitHubAPI.shared.fetchRepoInfo(repo: repoName, hasExistingRelease: false, checkETag: false)
        if let errorMsg = info.error {
            await MainActor.run {
                HUDPanel.shared.showCompletion(title: Translations.get("error"), subtitle: errorMsg, isSuccess: false)
                delegate.animateStatusIcon(with: .wiggle)
            }
            return false
        } else {
            let repoMeta = await GitHubAPI.shared.fetchRepoTags(repo: repoName)
            
            // Re-check for duplicates after async fetch to prevent race conditions (e.g. CMD+Z during fetch)
            if ConfigManager.shared.config.repos.contains(where: { $0.name.lowercased() == repoName.lowercased() }) {
                return true
            }
            
            let newRepo = RepoConfig(name: repoName, source: source, cask: cask, tags: repoMeta.tags ?? [], repoDescription: repoMeta.description)
            ConfigManager.shared.modifyConfig { cfg in
                cfg.repos.append(newRepo)
                cfg.lastAddedRepo = repoName
            }
            
            await MainActor.run {
                delegate.repoCache[repoName] = info
                delegate.updatePopularTagsCache()
                delegate.rebuildMenu()
                delegate.animateStatusIcon(with: .bounce)
                HUDPanel.shared.showCompletion(title: Translations.get("repoAdded"), subtitle: repoName, isSuccess: true)
                
                UserDefaults.standard.set(true, forKey: "HasUnreadPulse")
                delegate.updateStatusIcon(hasUpdates: true)
            }
            return true
        }
    }
    
    func processBrewSelection(caskName: String) async -> Bool {
        guard let delegate = delegate else { return false }
        
        // Early check: if any repo already has this cask, show duplicate message
        if ConfigManager.shared.config.repos.contains(where: { $0.cask?.lowercased() == caskName.lowercased() }) {
            await MainActor.run {
                HUDPanel.shared.showCompletion(title: Translations.get("error"), subtitle: Translations.get("repoExists"), isSuccess: false)
                delegate.animateStatusIcon(with: .wiggle)
            }
            return false
        }
        
        guard let url = URL(string: "https://formulae.brew.sh/api/cask/\(caskName).json") else { return false }
        do {
            let (data, response) = try await GitHubAPI.shared.data(from: url)
            
            // TAP casks (e.g. from custom taps) are not in the public API and return 404
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
                await MainActor.run {
                    let msg: String
                    if httpResponse.statusCode == 429 {
                        msg = Translations.get("apiTooManyRequests")
                    } else if httpResponse.statusCode == 403 {
                        msg = Translations.get("apiRateLimit")
                    } else {
                        msg = Translations.get("brewRepoNotFound").format(with: ["app_name": caskName])
                    }
                    HUDPanel.shared.showCompletion(title: Translations.get("brewErrorTitle"), subtitle: msg, isSuccess: false)
                    delegate.animateStatusIcon(with: .wiggle)
                }
                return false
            }
            
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                var repoName: String? = nil
                let regex = try NSRegularExpression(pattern: "github\\.com/([^/]+/[^/\\s\"]+)")
                
                let searchKeys = ["verified", "homepage", "url"]
                for key in searchKeys {
                    if repoName != nil { break }
                    var urlString = ""
                    if key == "verified" {
                        urlString = (json["url_specs"] as? [String: Any])?["verified"] as? String ?? ""
                    } else {
                        urlString = json[key] as? String ?? ""
                    }
                    
                    if !urlString.isEmpty {
                        let range = NSRange(location: 0, length: urlString.utf16.count)
                        if let match = regex.firstMatch(in: urlString, options: [], range: range) {
                            if let r = Range(match.range(at: 1), in: urlString) {
                                repoName = Utils.stripGitSuffix(String(urlString[r]))
                            }
                        }
                    }
                }
                
                if let r = repoName {
                    return await addRepo(repoName: r, source: "brew", cask: caskName)
                } else {
                    await MainActor.run {
                        HUDPanel.shared.showCompletion(title: Translations.get("brewErrorTitle"), subtitle: Translations.get("brewRepoNotFound").format(with: ["app_name": caskName]), isSuccess: false)
                        delegate.animateStatusIcon(with: .wiggle)
                    }
                    return false
                }
            }
        } catch {
            await MainActor.run {
                HUDPanel.shared.showCompletion(title: Translations.get("brewErrorTitle"), subtitle: Translations.get("brewRepoNotFound").format(with: ["app_name": caskName]), isSuccess: false)
                delegate.animateStatusIcon(with: .wiggle)
            }
        }
        return false
    }
    
    // MARK: - Single Repo Refresh (CMD+R on selected repo)
    
    func refreshSingleRepo(repoName: String) async {
        guard let delegate = delegate else { return }
        
        // Prevent duplicate parallel requests on the same repository
        guard !activeSingleRefreshes.contains(repoName) else { return }
        activeSingleRefreshes.insert(repoName)
        defer {
            activeSingleRefreshes.remove(repoName)
        }
        
        // Visual indicator on the status bar icon
        delegate.animateStatusIcon(with: .rotate)
        
        // Fetch all info concurrently (version, tags/description, and potential Cask)
        let cachedVersion = delegate.repoCache[repoName]?.version
        let looksLikeSHA = cachedVersion?.range(of: "^[0-9a-f]{7}$", options: .regularExpression) != nil
        let hasExistingRelease = cachedVersion != nil && !looksLikeSHA
        let hasExistingCommit = cachedVersion != nil && looksLikeSHA
        
        async let infoTask = GitHubAPI.shared.fetchRepoInfo(repo: repoName, hasExistingRelease: hasExistingRelease, hasExistingCommit: hasExistingCommit, checkETag: hasExistingRelease || hasExistingCommit)
        async let tagsTask = GitHubAPI.shared.fetchRepoTags(repo: repoName)
        async let caskTask: String? = {
            if HomebrewManager.shared.brewPath != nil {
                return await HomebrewManager.shared.findCaskForRepo(repoName: repoName)
            }
            return nil
        }()
        
        let (info, tagsMeta, foundCask) = await (infoTask, tagsTask, caskTask)
        
        // Race Condition Guard 1: Verify repo is still present in user config (not deleted while fetching)
        guard ConfigManager.shared.config.repos.contains(where: { $0.name.lowercased() == repoName.lowercased() }) else {
            return
        }
        
        // Update tags, description and Cask atomically under lock
        ConfigManager.shared.modifyConfig { cfg in
            guard let idx = cfg.repos.firstIndex(where: { $0.name.lowercased() == repoName.lowercased() }) else { return }
            if let tags = tagsMeta.tags {
                cfg.repos[idx].tags = tags
            }
            if let desc = tagsMeta.description {
                cfg.repos[idx].repoDescription = desc
            }
            if let cask = foundCask {
                cfg.repos[idx].source = "brew"
                cfg.repos[idx].cask = cask
            }
        }
        
        // Update cache & timestamp anchor to prevent full refresh overwriting
        if info.isNotModified {
            if var existing = delegate.repoCache[repoName] {
                existing.error = nil
                existing.errorCode = nil
                delegate.repoCache[repoName] = existing
            }
        } else {
            delegate.repoCache[repoName] = info
        }
        recentlyRefreshedRepos[repoName] = Date()
        
        // Re-render UI with fresh data
        delegate.updatePopularTagsCache()
        delegate.rebuildMenu(preserveScroll: true)
        ConfigManager.shared.saveCache(repoCache: delegate.repoCache, etags: GitHubAPI.shared.allETags())
        
        if let popover = delegate.releaseNotesPopover, popover.isShown,
           let vc = popover.contentViewController as? ReleaseNotesViewController,
           vc.currentRepoName == repoName,
           let displayInfo = delegate.repoCache[repoName] {
            vc.loadNotes(for: displayInfo, preserveState: true, isLoadingBody: !displayInfo.hasNotes && displayInfo.error == nil)
            fetchNotesDetails(for: displayInfo, in: vc, popover: popover)
        }

        delegate.animateStatusIcon(with: .bounce)
    }
}

