import Foundation
import Security

struct PersistentDiskCache: Codable {
    var repoCache: [String: RepoInfo]
    var etags: [String: String]
    var savedAt: Date
}

class ConfigManager {
    static let shared = ConfigManager()
    
    private let configDir: URL
    private let configFile: URL
    private let backupConfigFile: URL
    private let cacheFile: URL
    
    private let lock = NSRecursiveLock()
    private var _config: AppConfig
    private var _token: String?
    
    var config: AppConfig {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _config
        }
        set {
            lock.lock()
            _config = newValue
            lock.unlock()
        }
    }
    
    var token: String? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _token
        }
        set {
            lock.lock()
            _token = newValue
            lock.unlock()
        }
    }
    
    private let keychainService = "Mino"
    private let keychainAccount = "github_token"
    
    private init() {
        if let customDir = ProcessInfo.processInfo.environment["MINO_CONFIG_DIR"], !customDir.isEmpty {
            configDir = URL(fileURLWithPath: customDir)
        } else {
            let homeDir = FileManager.default.homeDirectoryForCurrentUser
            configDir = homeDir.appendingPathComponent(".config/Mino")
        }
        configFile = configDir.appendingPathComponent("repos.json")
        backupConfigFile = configDir.appendingPathComponent("repos.json.bak")
        cacheFile = configDir.appendingPathComponent("cache.json")
        
        self._config = AppConfig()
        self.loadConfig()
    }
    
    // MARK: - Persistent Disk Cache (ETags & Release Metadata)
    
    private let cacheQueue = DispatchQueue(label: "com.nad.mino.diskCacheQueue", qos: .utility)
    private var cacheGeneration: Int = 0
    private let cacheGenLock = NSLock()
    
    func loadCache() -> (repoCache: [String: RepoInfo], etags: [String: String], savedAt: Date?) {
        lock.lock()
        defer { lock.unlock() }
        
        guard FileManager.default.fileExists(atPath: cacheFile.path) else {
            return ([:], [:], nil)
        }
        
        do {
            let data = try Data(contentsOf: cacheFile)
            let cache = try JSONDecoder().decode(PersistentDiskCache.self, from: data)
            let trackedSet = Set(self._config.repos.map { $0.name.lowercased() })
            
            var validRepoCache: [String: RepoInfo] = [:]
            for (key, info) in cache.repoCache {
                if trackedSet.contains(key.lowercased()) {
                    validRepoCache[key] = info
                }
            }
            
            var validETags: [String: String] = [:]
            for (key, etag) in cache.etags {
                let baseKey = key.replacingOccurrences(of: ":commits", with: "")
                                 .replacingOccurrences(of: "#commits", with: "")
                if trackedSet.contains(baseKey.lowercased()) {
                    validETags[key] = etag
                }
            }
            
            return (validRepoCache, validETags, cache.savedAt)
        } catch {
            print("⚠️ [ConfigManager] Failed to load disk cache: \(error)")
            return ([:], [:], nil)
        }
    }
    
    func saveCache(repoCache: [String: RepoInfo], etags: [String: String]) {
        let cache = PersistentDiskCache(repoCache: repoCache, etags: etags, savedAt: Date())
        let targetURL = self.cacheFile
        
        cacheGenLock.lock()
        cacheGeneration += 1
        let currentGen = cacheGeneration
        cacheGenLock.unlock()
        
        cacheQueue.async { [weak self] in
            guard let self = self else { return }
            self.cacheGenLock.lock()
            let latestGen = self.cacheGeneration
            self.cacheGenLock.unlock()
            
            // Coalesce writes: if a newer saveCache or clearDiskCache was scheduled, discard stale write
            guard currentGen == latestGen else { return }
            
            do {
                let data = try JSONEncoder().encode(cache)
                try data.write(to: targetURL, options: .atomic)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: targetURL.path)
            } catch {
                print("⚠️ [ConfigManager] Failed to asynchronously save disk cache: \(error)")
            }
        }
    }
    
    func saveCacheSync(repoCache: [String: RepoInfo], etags: [String: String]) {
        cacheGenLock.lock()
        cacheGeneration += 1
        cacheGenLock.unlock()
        
        cacheQueue.sync {
            let cache = PersistentDiskCache(repoCache: repoCache, etags: etags, savedAt: Date())
            do {
                let data = try JSONEncoder().encode(cache)
                try data.write(to: self.cacheFile, options: .atomic)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: self.cacheFile.path)
            } catch {
                print("⚠️ [ConfigManager] Failed to synchronously save disk cache: \(error)")
            }
        }
    }
    
    func clearDiskCache() {
        lock.lock()
        defer { lock.unlock() }
        
        cacheGenLock.lock()
        cacheGeneration += 1
        cacheGenLock.unlock()
        
        cacheQueue.sync {
            try? FileManager.default.removeItem(at: self.cacheFile)
        }
    }
    
    func backupDiskCache() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        guard FileManager.default.fileExists(atPath: cacheFile.path) else { return nil }
        return try? Data(contentsOf: cacheFile)
    }
    
    func restoreDiskCache(from data: Data?) {
        guard let data = data else { return }
        lock.lock()
        defer { lock.unlock() }
        
        cacheGenLock.lock()
        cacheGeneration += 1
        cacheGenLock.unlock()
        
        cacheQueue.sync {
            try? data.write(to: self.cacheFile, options: .atomic)
        }
    }
    
    func loadConfig() {
        // Enforce strict POSIX permissions across directory and existing config files on startup
        ensureSecurePOSIXPermissions()
        
        var loadedSuccessfully = false
        let decoder = JSONDecoder()
        
        if FileManager.default.fileExists(atPath: configFile.path) {
            do {
                let data = try Data(contentsOf: configFile)
                if let decoded = try? decoder.decode(AppConfig.self, from: data) {
                    self.config = decoded
                    loadedSuccessfully = true
                    // Sync backup with valid config
                    try? data.write(to: backupConfigFile, options: .atomic)
                } else {
                    print("⚠️ [ConfigManager] Failed to parse \(configFile.path). Attempting recovery from backup...")
                    // Attempt backup recovery
                    if FileManager.default.fileExists(atPath: backupConfigFile.path),
                       let backupData = try? Data(contentsOf: backupConfigFile),
                       let backupDecoded = try? decoder.decode(AppConfig.self, from: backupData) {
                        self.config = backupDecoded
                        loadedSuccessfully = true
                        print("✅ [ConfigManager] Successfully recovered configuration from backup.")
                    } else {
                        print("❌ [ConfigManager] Failed to recover from backup. Preserving corrupt file to prevent data loss.")
                        let timestamp = Int(Date().timeIntervalSince1970)
                        let corruptFile = configDir.appendingPathComponent("repos.json.corrupt.\(timestamp)")
                        try? FileManager.default.copyItem(at: configFile, to: corruptFile)
                    }
                }
            } catch {
                print("Failed to read config file: \(error)")
            }
        } else {
            // First time run: no config exists yet, so saving defaults is safe
            loadedSuccessfully = true
            saveConfig()
        }
        
        // Only modify and persist downloadPath if we successfully loaded/initialized
        // to avoid accidentally overwriting a corrupted config file with empty defaults!
        if loadedSuccessfully {
            if self.config.downloadPath == nil {
                self.config.downloadPath = "~/Desktop"
                saveConfig()
            }
        }
        
        // The audit runner supplies its own in-memory credentials.
        #if !MINO_AUDIT_TESTS
        self.token = getTokenFromKeychain()
        #endif
    }
    
    /// Atomically mutates the configuration under lock and saves it by default.
    func modifyConfig(persist: Bool = true, _ mutation: (inout AppConfig) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        mutation(&_config)
        if persist {
            saveConfigLocked()
        }
    }
    
    func saveConfig() {
        lock.lock()
        defer { lock.unlock() }
        saveConfigLocked()
    }
    
    private func saveConfigLocked() {
        do {
            if !FileManager.default.fileExists(atPath: configDir.path) {
                try FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            } else {
                try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: configDir.path)
            }
            
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(_config)
            
            // If current configFile exists and is valid, back it up before replacing
            if FileManager.default.fileExists(atPath: configFile.path) {
                try? FileManager.default.removeItem(at: backupConfigFile)
                try? FileManager.default.copyItem(at: configFile, to: backupConfigFile)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backupConfigFile.path)
            }
            
            // Write atomically to prevent partial writes / truncation corruption
            try data.write(to: configFile, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: configFile.path)
        } catch {
            print("Failed to save config: \(error)")
        }
        
        NotificationCenter.default.post(name: Notification.Name("ConfigChanged"), object: nil)
    }
    
    // MARK: - POSIX Security Normalization
    
    /// Normalizes directory (0700) and file (0600) POSIX permissions for existing and legacy installations.
    func ensureSecurePOSIXPermissions() {
        let fm = FileManager.default
        if fm.fileExists(atPath: configDir.path) {
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: configDir.path)
        }
        for file in [configFile, backupConfigFile, cacheFile] {
            if fm.fileExists(atPath: file.path) {
                try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            }
        }
    }
    
    // MARK: - Atomic Domain Methods
    
    func addRepo(name: String, source: String = "manual", cask: String? = nil) {
        modifyConfig { cfg in
            if !cfg.repos.contains(where: { $0.name == name }) {
                cfg.repos.append(RepoConfig(name: name, source: source, cask: cask, tags: nil, repoDescription: nil, isFavorite: false))
                cfg.lastAddedRepo = name
            }
        }
    }
    
    func removeRepo(named name: String) {
        modifyConfig { cfg in
            cfg.repos.removeAll { $0.name == name }
        }
    }
    
    func toggleFavorite(for repoName: String) {
        modifyConfig { cfg in
            if let idx = cfg.repos.firstIndex(where: { $0.name == repoName }) {
                let current = cfg.repos[idx].isFavorite ?? false
                cfg.repos[idx].isFavorite = !current
            }
        }
    }
    
    func updateDownloadPath(_ path: String) {
        modifyConfig { cfg in
            cfg.downloadPath = path
        }
    }
    
    // MARK: - Keychain Methods
    
    func saveTokenToKeychain(_ token: String) -> Bool {
        guard let data = token.data(using: .utf8) else { return false }
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        
        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        
        let updateStatus = SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        } else if updateStatus == errSecItemNotFound {
            var newItem = query
            newItem[kSecValueData as String] = data
            newItem[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(newItem as CFDictionary, nil)
            return addStatus == errSecSuccess
        }
        
        return false
    }
    
    func getTokenFromKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: kCFBooleanTrue!,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        
        if status == errSecSuccess,
           let data = item as? Data,
           let token = String(data: data, encoding: .utf8) {
            return token
        }
        return nil
    }
    
    func deleteTokenFromKeychain() -> Bool {
        let queryDelete: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        let status = SecItemDelete(queryDelete as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
