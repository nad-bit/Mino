import Cocoa

/// Manages the periodic refresh cycle: timers, countdown display,
/// burst-fetching from GitHub, tag backfill, and cask discovery.
@MainActor
class RefreshCoordinator {
    
    weak var delegate: AppDelegate?
    
    static func truncateToMinute(_ date: Date) -> Date {
        guard date != Date.distantPast else { return date }
        let cal = Calendar.current
        let components = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return cal.date(from: components) ?? date
    }
    
    var lastRefreshTime: Date {
        get {
            guard let date = UserDefaults.standard.object(forKey: "LastRefreshDate") as? Date else {
                return Date.distantPast
            }
            // Self-healing: if a timestamp in the future was previously recorded, fix it immediately
            if date > Date() {
                let now = RefreshCoordinator.truncateToMinute(Date())
                UserDefaults.standard.set(now, forKey: "LastRefreshDate")
                return now
            }
            return date
        }
        set {
            let clamped = min(RefreshCoordinator.truncateToMinute(newValue), RefreshCoordinator.truncateToMinute(Date()))
            UserDefaults.standard.set(clamped, forKey: "LastRefreshDate")
        }
    }
    
    var countdownTimer: Timer?
    var exactRefreshTimer: Timer?
    var isRefreshing = false
    private(set) var inFlightAnchorDate: Date?
    var lastRefreshAttempt: Date = Date.distantPast
    private var wakeObserver: Any?
    
    init(delegate: AppDelegate) {
        self.delegate = delegate
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemWake()
            }
        }
    }
    
    deinit {
        if let obs = wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        exactRefreshTimer?.invalidate()
        countdownTimer?.invalidate()
    }
    
    private func handleSystemWake() {
        let refreshMinutes = ConfigManager.shared.config.refreshMinutes
        let nextDate = lastRefreshTime.addingTimeInterval(TimeInterval(refreshMinutes * 60))
        if nextDate.timeIntervalSinceNow <= 0 && !isRefreshing {
            triggerFullRefresh(nil)
        } else {
            scheduleExactTimer()
        }
    }
    
    // MARK: - Timers
    
    func scheduleExactTimer() {
        exactRefreshTimer?.invalidate()
        exactRefreshTimer = nil
        
        let baseDate = inFlightAnchorDate ?? lastRefreshTime
        guard baseDate != Date.distantPast else { return }
        let refreshMinutes = ConfigManager.shared.config.refreshMinutes
        let nextDate = baseDate.addingTimeInterval(TimeInterval(refreshMinutes * 60))
        let delay = nextDate.timeIntervalSinceNow
        
        if delay <= 0 {
            if !isRefreshing {
                Task { @MainActor [weak self] in
                    self?.triggerFullRefresh(nil)
                }
            }
        } else {
            let timer = Timer(fire: nextDate, interval: 0, repeats: false) { [weak self] _ in
                Task { @MainActor in
                    self?.triggerFullRefresh(nil)
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            exactRefreshTimer = timer
        }
    }
    
    func startTimers() {
        countdownTimer?.invalidate()
        let timer = Timer(timeInterval: Constants.countdownTimerIntervalSeconds, target: self, selector: #selector(updateCountdown), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        countdownTimer = timer
        
        scheduleExactTimer()
    }
    
    func getRefreshTitle() -> String {
        if isRefreshing { return Translations.get("refreshing") }
        
        let refreshMinutes = ConfigManager.shared.config.refreshMinutes
        let baseTime = (lastRefreshTime != Date.distantPast) ? lastRefreshTime : lastRefreshAttempt
        let nextRefreshDate = baseTime.addingTimeInterval(TimeInterval(refreshMinutes * 60))
        let nextRefreshSeconds = nextRefreshDate.timeIntervalSince(Date())
        
        let refreshNow = Translations.get("refreshNow")
        if baseTime != Date.distantPast && nextRefreshSeconds > 0 {
            let totalMinutes = Int(ceil(nextRefreshSeconds / 60))
            let h = totalMinutes / 60
            let m = totalMinutes % 60
            
            if h > 0 {
                if m > 0 {
                    return "\(refreshNow) (\(h)h \(m)min)"
                } else {
                    return "\(refreshNow) (\(h)h)"
                }
            } else {
                return "\(refreshNow) (\(m) min)"
            }
        }
        return refreshNow
    }
    
    @objc func updateCountdown() {
        guard let delegate = delegate else { return }
        if isRefreshing { return }
        
        let refreshMinutes = ConfigManager.shared.config.refreshMinutes
        let nextRefreshDate = lastRefreshTime.addingTimeInterval(TimeInterval(refreshMinutes * 60))
        let nextRefreshSeconds = nextRefreshDate.timeIntervalSince(Date())
        
        // Lightweight update of repository age labels and header title
        delegate.footerView?.updateTimeText(getRefreshTitle(), isRefreshing: isRefreshing)
        
        delegate.mainPopoverVC.updateAllAgeLabels()
        for repoView in delegate.mainPopoverVC.repoViews {
            repoView.updateAgeDisplay()
        }
        
        if nextRefreshSeconds <= 0 {
            triggerFullRefresh(nil)
        }
    }
    
    // MARK: - Full Refresh
    
    @objc func triggerFullRefresh(_ sender: Any?) {
        guard let delegate = delegate else { return }
        if isRefreshing { return }
        isRefreshing = true
        
        // Anchor to the current minute (strictly capped at current time, never in the future).
        // Kept in-flight during network operations to prevent timer drift and ensure subsequent
        // refreshes align precisely to the first second (:00) of the target minute.
        let anchorDate = RefreshCoordinator.truncateToMinute(Date())
        self.inFlightAnchorDate = anchorDate
        scheduleExactTimer()
        
        delegate.footerView?.updateTimeText(Translations.get("refreshing"), isRefreshing: true)
        delegate.headerView?.setRefreshing(true, initialProgress: 0.05)
        delegate.refreshQuickAddState()
        delegate.setStatusIconRefreshing(true)
        
        let startTime = Date()
        
        // 1. Optimized prioritized sorting (O(N) lookup preparation)
        let repoConfigs = ConfigManager.shared.config.repos
        let configMap = Dictionary(repoConfigs.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        
        let sortedRepos = repoConfigs.map { $0.name }.sorted { a, b in
            // Favorites first
            let isFavA = configMap[a]?.isFavorite ?? false
            let isFavB = configMap[b]?.isFavorite ?? false
            if isFavA != isFavB { return isFavA }
            
            // New repositories (no cached data) next
            let dateA = delegate.repoCache[a]?.date
            let dateB = delegate.repoCache[b]?.date
            if (dateA == nil) != (dateB == nil) { return dateA == nil }
            
            // Most recent releases first
            return (dateA ?? "") > (dateB ?? "")
        }
        
        Task { [weak self, weak delegate] in
            guard let self = self, let delegate = delegate else { return }
            
            // 2. Controlled concurrent fetching: worker pool prevents GitHub secondary rate limit bursts
            var results: [(String, RepoInfo)] = []
            let maxConcurrentTasks = Constants.threadPoolMaxWorkers
            
            await withTaskGroup(of: (String, RepoInfo).self) { group in
                var repoIterator = sortedRepos.makeIterator()
                
                // Seed initial concurrent worker batch
                for _ in 0..<maxConcurrentTasks {
                    guard let repo = repoIterator.next() else { break }
                    let cached = delegate.repoCache[repo]
                    let cachedVersion = cached?.version
                    let looksLikeSHA = cachedVersion?.range(of: "^[0-9a-f]{7}$", options: .regularExpression) != nil
                    let hasMissingDownloads = cached?.assets?.contains(where: { !$0.isSourceArchive && $0.downloadCount == nil }) ?? false
                    let hasExistingRelease = cachedVersion != nil && !looksLikeSHA && !hasMissingDownloads
                    let hasExistingCommit = cachedVersion != nil && looksLikeSHA
                    
                    group.addTask {
                        let info = await GitHubAPI.shared.fetchRepoInfo(repo: repo, hasExistingRelease: hasExistingRelease, hasExistingCommit: hasExistingCommit)
                        return (repo, info)
                    }
                }
                
                // As each worker completes, enqueue the next repo
                for await result in group {
                    results.append(result)
                    let totalCount = max(1, sortedRepos.count)
                    let fraction = max(0.05, min(1.0, Double(results.count) / Double(totalCount)))
                    await MainActor.run {
                        delegate.headerView?.updateProgress(fraction: fraction)
                    }
                    if let nextRepo = repoIterator.next() {
                        let cached = delegate.repoCache[nextRepo]
                        let cachedVersion = cached?.version
                        let looksLikeSHA = cachedVersion?.range(of: "^[0-9a-f]{7}$", options: .regularExpression) != nil
                        let hasMissingDownloads = cached?.assets?.contains(where: { !$0.isSourceArchive && $0.downloadCount == nil }) ?? false
                        let hasExistingRelease = cachedVersion != nil && !looksLikeSHA && !hasMissingDownloads
                        let hasExistingCommit = cachedVersion != nil && looksLikeSHA
                        
                        group.addTask {
                            let info = await GitHubAPI.shared.fetchRepoInfo(repo: nextRepo, hasExistingRelease: hasExistingRelease, hasExistingCommit: hasExistingCommit)
                            return (nextRepo, info)
                        }
                    }
                }
            }
            
            // All fetches done, safely update the UI properties from within the MainActor Context
            var hasFreshUpdates = false
            let lastNotifiedVersions = UserDefaults.standard.dictionary(forKey: "LastNotifiedVersions") as? [String: String] ?? [:]
            var updatedNotifiedVersions = lastNotifiedVersions

            for (repo, info) in results {
                // Avoid overwriting a targeted single-repo refresh that ran while or right before this batch finished
                if delegate.repoCoordinator.isSingleRefreshing(repo: repo) || delegate.repoCoordinator.wasRecentlyRefreshed(repo: repo) {
                    continue
                }
                
                // If 304 Not Modified: Existing cached release is still latest.
                // Clear any transient error on existing cache, keep version/date/body/assets intact.
                if info.isNotModified {
                    if var existingInfo = delegate.repoCache[repo], existingInfo.version != nil {
                        existingInfo.error = nil
                        existingInfo.errorCode = nil
                        delegate.repoCache[repo] = existingInfo
                    } else {
                        GitHubAPI.shared.setETag(nil, for: repo)
                        GitHubAPI.shared.setETag(nil, for: "\(repo):commits")
                    }
                    continue
                }
                
                if let currentVersion = info.version {
                    if let oldVersion = lastNotifiedVersions[repo] {
                        if currentVersion != oldVersion {
                            hasFreshUpdates = true
                            updatedNotifiedVersions[repo] = currentVersion
                        }
                    } else if delegate.repoCache[repo] != nil || ConfigManager.shared.config.repos.contains(where: { $0.name == repo }) {
                        // It's a repo we know about but haven't notified for this specific version yet
                        hasFreshUpdates = true
                        updatedNotifiedVersions[repo] = currentVersion
                    }
                }

                if info.error != nil {
                    // Update only checking error, but preserve version/date/body
                    if var existingInfo = delegate.repoCache[repo] {
                        existingInfo.error = info.error
                        existingInfo.errorCode = info.errorCode
                        // We intentionally don't update version to keep the cache alive
                        delegate.repoCache[repo] = existingInfo
                    } else {
                        // If it's a completely new repo and we hit an error on first fetch
                        delegate.repoCache[repo] = info
                    }
                } else {
                    // Successful fetch: replace entirely
                    delegate.repoCache[repo] = info
                }
            }
            
            if hasFreshUpdates {
                UserDefaults.standard.set(updatedNotifiedVersions, forKey: "LastNotifiedVersions")
                UserDefaults.standard.set(true, forKey: "HasUnreadPulse")
            }
            
            // Ensure the "Refreshing..." status remains visible for at least 1 second 
            // to provide consistent visual feedback even for very fast updates.
            let elapsed = Date().timeIntervalSince(startTime)
            if elapsed < 1.0 {
                try? await Task.sleep(nanoseconds: UInt64((1.0 - elapsed) * 1_000_000_000))
            }
            
            let successCount = results.filter { $0.1.error == nil }.count
            let isBatchSuccessful = (successCount > 0) || results.isEmpty
            
            self.lastRefreshAttempt = anchorDate
            if isBatchSuccessful {
                self.lastRefreshTime = anchorDate
            }
            self.inFlightAnchorDate = nil
            self.isRefreshing = false
            delegate.headerView?.setRefreshing(false)
            delegate.setStatusIconRefreshing(false)
            if hasFreshUpdates {
                delegate.updateStatusIcon(hasUpdates: true)
            }
            
            // Release accumulated HTTP connection pools, TLS session tickets,
            // and internal Foundation caches that grow over days of continuous use.
            GitHubAPI.shared.resetSession()
            
            if isBatchSuccessful {
                self.startTimers()
            } else {
                // If every single repo failed (network outage / rate limit), schedule a faster 5-minute retry
                self.scheduleRetryTimer(delaySeconds: 300)
            }
            
            delegate.updatePopularTagsCache()
            delegate.refreshQuickAddState()
            delegate.rebuildMenu(preserveScroll: true)
            DispatchQueue.main.async { [weak delegate] in
                delegate?.showRefreshReflection()
            }
            
            ConfigManager.shared.saveCache(
                repoCache: delegate.repoCache,
                etags: GitHubAPI.shared.allETags()
            )
            
            delegate.footerView?.updateTimeText(self.getRefreshTitle(), isRefreshing: false)
            delegate.footerView?.updateRepoCount()
        }
    }
    
    private func scheduleRetryTimer(delaySeconds: TimeInterval) {
        exactRefreshTimer?.invalidate()
        let retryDate = Date().addingTimeInterval(delaySeconds)
        let timer = Timer(fire: retryDate, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.triggerFullRefresh(nil)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        exactRefreshTimer = timer
        
        countdownTimer?.invalidate()
        let cTimer = Timer(timeInterval: 1.0, target: self, selector: #selector(updateCountdown), userInfo: nil, repeats: true)
        RunLoop.main.add(cTimer, forMode: .common)
        countdownTimer = cTimer
    }
    
    // MARK: - Tag & Description Backfill
    
    /// Silently fetches topics and description for legacy repositories
    /// to enable zero-configuration hashtag searching and About display in Notes.
    /// Scaled for large collections (e.g. 900+ repos) using a worker pool and pacing.
    func startTagBackfillSequence() {
        Task { [weak self] in
            guard let self = self, let delegate = self.delegate else { return }
            
            let reposToUpdate = ConfigManager.shared.config.repos.compactMap { repo -> String? in
                return (repo.tags == nil || repo.repoDescription == nil) ? repo.name : nil
            }
            
            guard !reposToUpdate.isEmpty else { return }
            
            var didUpdateAny = false
            let maxConcurrent = 4
            var repoIterator = reposToUpdate.makeIterator()
            // Global rate limiter enforcing max 4 requests/sec (min 250ms spacing globally across all workers)
            let rateLimiter = GlobalRateLimiter(minInterval: 0.25)
            
            await withTaskGroup(of: (String, (tags: [String]?, description: String?)).self) { group in
                for _ in 0..<maxConcurrent {
                    guard let nextRepo = repoIterator.next() else { break }
                    if delegate.repoCoordinator.wasRecentlyRefreshed(repo: nextRepo) { continue }
                    group.addTask {
                        await rateLimiter.acquire()
                        let res = await GitHubAPI.shared.fetchRepoTags(repo: nextRepo)
                        return (nextRepo, res)
                    }
                }
                
                var processedCount = 0
                for await (repoName, result) in group {
                    await MainActor.run {
                        if let currentIndex = ConfigManager.shared.config.repos.firstIndex(where: { $0.name == repoName }) {
                            ConfigManager.shared.config.repos[currentIndex].tags = result.tags ?? []
                            if let desc = result.description {
                                ConfigManager.shared.config.repos[currentIndex].repoDescription = desc
                            }
                            didUpdateAny = true
                        }
                    }
                    processedCount += 1
                    if processedCount % 50 == 0 {
                        await MainActor.run {
                            ConfigManager.shared.saveConfig()
                            delegate.updatePopularTagsCache()
                        }
                    }
                    
                    if let nextRepo = repoIterator.next() {
                        if delegate.repoCoordinator.wasRecentlyRefreshed(repo: nextRepo) { continue }
                        group.addTask {
                            await rateLimiter.acquire()
                            let res = await GitHubAPI.shared.fetchRepoTags(repo: nextRepo)
                            return (nextRepo, res)
                        }
                    }
                }
            }
            
            // Once all repos are processed, save and update the cache for menu display
            if didUpdateAny {
                await MainActor.run {
                    ConfigManager.shared.saveConfig()
                    delegate.updatePopularTagsCache()
                    delegate.rebuildMenu(preserveScroll: true)
                }
            }
        }
    }
}
