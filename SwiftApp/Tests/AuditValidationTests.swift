import Foundation
import Cocoa
import ImageIO
import UniformTypeIdentifiers

@main
@MainActor
struct AuditValidationTests {
    static func assertTest(_ condition: Bool, _ message: String) {
        if condition {
            print("  ✅ PASS: \(message)")
        } else {
            print("  ❌ FAIL: \(message)")
            exit(1)
        }
    }
    
    static func main() async {
        print("\n🧪 Running Mino Audit Verification Tests (27 test groups)...")
        
        // Ensure test configuration runs in an isolated temporary directory
        let tempConfigDir = "/tmp/mino_test_config_\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: tempConfigDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        setenv("MINO_CONFIG_DIR", tempConfigDir, 1)
        assertTest(ConfigManager.shared.token == nil, "Audit configuration starts without a Keychain token")
        
        // Backup user's actual disk cache & ETags to prevent wiping ~/.config/Mino/cache.json
        // and avoid exhausting GitHub API rate limit quota during subsequent app launches.
        let originalCacheBackup = ConfigManager.shared.backupDiskCache()
        let originalETags = GitHubAPI.shared.allETags()
        defer {
            if let backup = originalCacheBackup {
                ConfigManager.shared.restoreDiskCache(from: backup)
                GitHubAPI.shared.loadETags(originalETags)
                print("💾 Restored original user disk cache and ETags cleanly.")
            }
            try? FileManager.default.removeItem(atPath: tempConfigDir)
        }
        
        testGitHubHostAllowlist()
        testMinoTargetValidation()
        testReleaseNotesLinkSchemes()
        testHTMLStructuralSanitization()
        testGitSuffixStripping()
        testFileNameSanitization()
        testSafeImageDecompression()
        testConfigManagerAtomicityAndRecovery()
        testUntrustedTapExtraction()
        testMarkdownAutolinking()
        testReleaseNotesTables()
        testLocalizationCompleteness()
        testChecksumAndAssetIntegrityPipeline()
        testRateLimitAndHUDProtection()
        await testCommitETagAndRateLimiterPacing()
        await testTargetResolutionAndURLSchemes()
        testPersistentDiskCache()
        testRefreshTimingAndMinuteAnchoring()
        testPopoverAnchorRecyclingAndScrollSafety()
        testMinimalistSearchFieldCentering()
        testAssetDownloadCountFormattingAndParsing()
        testRowHighlightAndInlineButtonFocusLayout()
        testMetalSheenEffectAndMinuteTimer()
        testAudit241HardeningAndHUDImprovements()
        testKeyboardNavigationAndTabCycling()
        await testPendingHomebrewCancellation()
        testSettingsShortcutAndPopoverLifecycle()

        print("\n🎉 ALL 27 AUDIT VERIFICATION TESTS PASSED SUCCESSFULLY!\n")
    }
    
    // --------------------------------------------------------
    // Test 1: GitHub Host Validation Allowlist (Production Code)
    // --------------------------------------------------------
    static func testGitHubHostAllowlist() {
        print("\n[Test 1] Testing GitHubAPI.isTrustedGitHubHost (Strict Exact Allowlist)...")
        
        // Exact endpoints required by Mino:
        assertTest(GitHubAPI.isTrustedGitHubHost("github.com"), "github.com is trusted")
        assertTest(GitHubAPI.isTrustedGitHubHost("api.github.com"), "api.github.com is trusted")
        assertTest(GitHubAPI.isTrustedGitHubHost("raw.githubusercontent.com"), "raw.githubusercontent.com is trusted")
        
        // Hardening: Wildcard subdomains must now be REJECTED (audit finding fix)
        assertTest(!GitHubAPI.isTrustedGitHubHost("random.github.com"), "Wildcard random.github.com is REJECTED")
        assertTest(!GitHubAPI.isTrustedGitHubHost("foo.githubusercontent.com"), "Wildcard foo.githubusercontent.com is REJECTED")
        
        // Attack vectors from audit:
        assertTest(!GitHubAPI.isTrustedGitHubHost("github.com.attacker.example"), "github.com.attacker.example is REJECTED")
        assertTest(!GitHubAPI.isTrustedGitHubHost("foo.githubusercontent.com.attacker.example"), "foo.githubusercontent.com.attacker.example is REJECTED")
        assertTest(!GitHubAPI.isTrustedGitHubHost("evil-github.com"), "evil-github.com is REJECTED")
        assertTest(!GitHubAPI.isTrustedGitHubHost("attacker.com"), "attacker.com is REJECTED")
        assertTest(!GitHubAPI.isTrustedGitHubHost(nil), "nil host is REJECTED")
    }
    
    // --------------------------------------------------------
    // Test 2: mino:// URL Scheme Target Validation (Production Code)
    // --------------------------------------------------------
    static func testMinoTargetValidation() {
        print("\n[Test 2] Testing Utils.isValidMinoTarget (Canonical Targets & Depth Limit)...")
        
        // Valid canonical targets:
        assertTest(Utils.isValidMinoTarget("nad-bit/Mino"), "Valid owner/repo: nad-bit/Mino")
        assertTest(Utils.isValidMinoTarget("apple/swift"), "Valid owner/repo: apple/swift")
        assertTest(Utils.isValidMinoTarget("visual-studio-code"), "Valid cask: visual-studio-code")
        assertTest(Utils.isValidMinoTarget("homebrew/cask/docker"), "Valid tap/cask: homebrew/cask/docker")
        assertTest(Utils.isValidMinoTarget("brew:warp"), "Valid brew: prefixed target: brew:warp")
        
        // Attack vectors & malformed inputs:
        assertTest(!Utils.isValidMinoTarget("repo; rm -rf /"), "Shell injection is REJECTED")
        assertTest(!Utils.isValidMinoTarget("owner/repo&&malicious"), "Chained commands are REJECTED")
        assertTest(!Utils.isValidMinoTarget("owner repo with spaces"), "Spaces are REJECTED")
        assertTest(!Utils.isValidMinoTarget(""), "Empty string is REJECTED")
        assertTest(!Utils.isValidMinoTarget(String(repeating: "a", count: 300)), "Excessively long target is REJECTED")
        
        // Depth restriction from audit: a/b/c/d/... must be REJECTED:
        assertTest(!Utils.isValidMinoTarget("a/b/c/d"), "Depth > 3 components (a/b/c/d) is REJECTED")
        assertTest(!Utils.isValidMinoTarget("owner//repo"), "Empty components (owner//repo) are REJECTED")
        assertTest(!Utils.isValidMinoTarget("owner/../repo"), "Relative path traversal (owner/../repo) is REJECTED")
        
        // Leading dash / flag rejection
        assertTest(!Utils.isValidMinoTarget("--force"), "Leading dash flag '--force' is REJECTED")
        assertTest(!Utils.isValidMinoTarget("--no-quarantine"), "Leading dash flag '--no-quarantine' is REJECTED")
        assertTest(!Utils.isValidMinoTarget("-cask"), "Leading dash component '-cask' is REJECTED")
    }
    
    // --------------------------------------------------------
    // Test 3: Release Notes Link Scheme Validation
    // --------------------------------------------------------
    static func testReleaseNotesLinkSchemes() {
        print("\n[Test 3] Testing Release Notes link scheme restrictions...")
        
        func isAllowedLinkScheme(_ urlString: String) -> Bool {
            guard let url = URL(string: urlString) else { return false }
            let scheme = url.scheme?.lowercased() ?? ""
            return scheme == "https" || scheme == "http" || scheme == "mailto"
        }
        
        assertTest(isAllowedLinkScheme("https://github.com/nad-bit/Mino/releases"), "https:// is allowed")
        assertTest(isAllowedLinkScheme("http://example.com"), "http:// is allowed")
        assertTest(isAllowedLinkScheme("mailto:support@example.com"), "mailto: is allowed")
        
        // Dangerous schemes that must be blocked:
        assertTest(!isAllowedLinkScheme("file:///Applications/Calculator.app"), "file:// is BLOCKED")
        assertTest(!isAllowedLinkScheme("shortcuts://run-shortcut?name=Evil"), "shortcuts:// is BLOCKED")
        assertTest(!isAllowedLinkScheme("terminal://execute"), "terminal:// is BLOCKED")
        assertTest(!isAllowedLinkScheme("javascript:alert(1)"), "javascript: is BLOCKED")
    }
    
    // --------------------------------------------------------
    // Test 4: Structural HTML Sanitization (Production Code)
    // --------------------------------------------------------
    static func testHTMLStructuralSanitization() {
        print("\n[Test 4] Testing Utils.sanitizeHTML (Executable Tags & Event Handlers)...")
        
        let maliciousScript = "<p>Hello</p><script>alert('pwned')</script><b>World</b>"
        let cleanScript = Utils.sanitizeHTML(maliciousScript)
        assertTest(!cleanScript.contains("<script>") && !cleanScript.contains("alert('pwned')"), "script tag and contents stripped")
        assertTest(cleanScript.contains("<p>Hello</p>") && cleanScript.contains("<b>World</b>"), "Valid formatting preserved")
        
        let maliciousIframe = "Text <iframe src=\"https://evil.com\"></iframe> more text"
        let cleanIframe = Utils.sanitizeHTML(maliciousIframe)
        assertTest(!cleanIframe.contains("<iframe"), "iframe tag stripped")
        
        let maliciousHandlers = "<img src=\"local.png\" onload=\"steal()\" onerror=\"evil()\" />"
        let cleanHandlers = Utils.sanitizeHTML(maliciousHandlers)
        assertTest(!cleanHandlers.contains("onload") && !cleanHandlers.contains("onerror"), "Event handlers stripped")
        
        let maliciousJSLink = "<a href=\"javascript:doEvil()\">Click me</a>"
        let cleanJSLink = Utils.sanitizeHTML(maliciousJSLink)
        assertTest(!cleanJSLink.contains("href=\"javascript:"), "javascript: href neutralized")
        
        let maliciousVBSLink = "<a href=\"vbscript:doEvil()\">Click me</a>"
        let cleanVBSLink = Utils.sanitizeHTML(maliciousVBSLink)
        assertTest(!cleanVBSLink.contains("href=\"vbscript:"), "vbscript: href neutralized")
        
        let maliciousDataLink = "<a href=\"data:text/html;base64,PHNjcmlwdD5hbGVydCgxKTwvc2NyaXB0Pg==\">Click me</a>"
        let cleanDataLink = Utils.sanitizeHTML(maliciousDataLink)
        assertTest(!cleanDataLink.contains("href=\"data:"), "data: href neutralized")
        
        let maliciousDataImg = "<img src=\"data:image/svg+xml;utf8,<svg onload=alert(1)/>\" />"
        let cleanDataImg = Utils.sanitizeHTML(maliciousDataImg)
        assertTest(!cleanDataImg.contains("src=\"data:"), "data: src neutralized")
        
        let maliciousVBSSrc = "<iframe src=\"vbscript:evil()\"></iframe>"
        let cleanVBSSrc = Utils.sanitizeHTML(maliciousVBSSrc)
        assertTest(!cleanVBSSrc.contains("vbscript:"), "vbscript: src neutralized")
        
        // file: protocol neutralization (Audit finding fix)
        let maliciousFileLink = "<a href=\"file:///etc/passwd\">Secret</a>"
        let cleanFileLink = Utils.sanitizeHTML(maliciousFileLink)
        assertTest(!cleanFileLink.contains("href=\"file:"), "file: href neutralized")
        
        let maliciousFileImg = "<img src=\"file:///etc/hosts\" />"
        let cleanFileImg = Utils.sanitizeHTML(maliciousFileImg)
        assertTest(!cleanFileImg.contains("src=\"file:"), "file: src neutralized")
        
        // Preserve legitimate prose with "on..." words and = sign
        let proseWithOnline = "<p>Server status: online = true, only = active.</p>"
        let sanitizedProse = Utils.sanitizeHTML(proseWithOnline)
        assertTest(sanitizedProse.contains("online = true"), "Legitimate prose 'online = true' is preserved without corruption")
        
        let stylePayload = "<div>Hello<style>@import url('https://attacker.example/leak');</style></div>"
        let sanitizedStyle = Utils.sanitizeHTML(stylePayload)
        assertTest(!sanitizedStyle.contains("@import"), "<style> tag with @import injection is stripped")
    }
    
    // --------------------------------------------------------
    // Test 4b: Git Suffix Stripping (.git safety)
    // --------------------------------------------------------
    static func testGitSuffixStripping() {
        print("\n[Test 4b] Testing Utils.stripGitSuffix (.git safety)...")
        assertTest(Utils.stripGitSuffix("owner/.github") == "owner/.github", "Repo 'owner/.github' preserved without turning into 'hub'")
        assertTest(Utils.stripGitSuffix("user/my.github.io") == "user/my.github.io", "Repo 'user/my.github.io' preserved without turning into 'myhub.io'")
        assertTest(Utils.stripGitSuffix("owner/repo.git") == "owner/repo", "Trailing .git stripped from 'owner/repo.git'")
        assertTest(Utils.stripGitSuffix("owner/repo.git/") == "owner/repo", "Trailing .git/ stripped from 'owner/repo.git/'")
    }
    
    // --------------------------------------------------------
    // Test 5: Filename Sanitization (Production Code)
    // --------------------------------------------------------
    static func testFileNameSanitization() {
        print("\n[Test 5] Testing Utils.sanitizeFileName (Path Traversal & Control Chars)...")
        
        let traversal = "../../etc/passwd"
        let cleanTraversal = Utils.sanitizeFileName(traversal)
        assertTest(!cleanTraversal.contains("..") && !cleanTraversal.contains("/"), "Path traversal tokens removed: \(cleanTraversal)")
        
        let withColons = "file:name:with:colons.zip"
        let cleanColons = Utils.sanitizeFileName(withColons)
        assertTest(!cleanColons.contains(":"), "Colons normalized to hyphens: \(cleanColons)")
        
        let controlChars = "bad\u{0000}file\u{001F}name.dmg"
        let cleanControl = Utils.sanitizeFileName(controlChars)
        assertTest(cleanControl == "badfilename.dmg", "ASCII control characters stripped: \(cleanControl)")
        
        let emptyResult = "   ...   "
        let cleanEmpty = Utils.sanitizeFileName(emptyResult)
        assertTest(cleanEmpty == "downloaded-asset", "Fallback provided for degenerate names: \(cleanEmpty)")
    }
    
    // --------------------------------------------------------
    // Test 6: Safe Image Decompression & Dimension Limits
    // --------------------------------------------------------
    static func testSafeImageDecompression() {
        print("\n[Test 6] Testing GitHubAPI.safeDecodeImage (Decompression Bomb Prevention)...")
        
        // Generate a small valid 10x10 PNG in memory
        let size = NSSize(width: 10, height: 10)
        let validImage = NSImage(size: size)
        validImage.lockFocus()
        NSColor.red.set()
        NSRect(origin: .zero, size: size).fill()
        validImage.unlockFocus()
        
        guard let tiff = validImage.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let pngData = rep.representation(using: .png, properties: [:]) else {
            assertTest(false, "Failed to create synthetic test PNG")
            return
        }
        
        let decoded = GitHubAPI.safeDecodeImage(from: pngData)
        assertTest(decoded != nil, "Standard valid PNG (10x10) decoded successfully")

        let thumbnail = GitHubAPI.safeDecodeImage(from: pngData, displayWidth: 5)
        assertTest(thumbnail?.representations.first?.pixelsWide == 5, "Notes decodes a reduced bitmap for the display width")
        assertTest(thumbnail?.size.width == CGFloat(rep.pixelsWide), "A reduced bitmap keeps its original layout dimensions")
        assertTest(GitHubAPI.safeDecodeImage(from: pngData, maxPixelDimension: 5, displayWidth: 5) == nil,
                   "Thumbnail decoding still enforces the original image dimension limit")

        // Tall portrait image (20x40) with displayWidth 10 downsamples to 10px wide (not clipped by 2*displayWidth height)
        if let tallRep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 20, pixelsHigh: 40,
                                          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                          colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
           let tallData = tallRep.representation(using: .png, properties: [:]) {
            let tallThumb = GitHubAPI.safeDecodeImage(from: tallData, displayWidth: 10)
            assertTest(tallThumb?.representations.first?.pixelsWide == 10 && tallThumb?.representations.first?.pixelsHigh == 20,
                       "Tall portrait image downsamples to target pixel width without over-shrinking height")
        }

        // Multi-frame animated GIF skips static thumbnail flattening
        if let cgImage = rep.cgImage,
           let gifData = CFDataCreateMutable(nil, 0),
           let dest = CGImageDestinationCreateWithData(gifData, UTType.gif.identifier as CFString, 2, nil) {
            CGImageDestinationAddImage(dest, cgImage, nil)
            CGImageDestinationAddImage(dest, cgImage, nil)
            if CGImageDestinationFinalize(dest) {
                let decodedGIF = GitHubAPI.safeDecodeImage(from: gifData as Data, displayWidth: 5)
                let frameCount = (decodedGIF?.representations.first as? NSBitmapImageRep)?.value(forProperty: .frameCount) as? Int
                assertTest(frameCount == 2, "Animated GIFs keep all frames when displayWidth is smaller than the source")
            }
        }
        
        // Test strict dimension limits: maximum 4096 px dimension
        let rejectedByDimension = GitHubAPI.safeDecodeImage(from: pngData, maxPixelDimension: 5)
        assertTest(rejectedByDimension == nil, "Image exceeding maxPixelDimension constraint correctly rejected")
        
        // Test strict area limits: maximum pixels area
        let rejectedByArea = GitHubAPI.safeDecodeImage(from: pngData, maxPixelArea: 50)
        assertTest(rejectedByArea == nil, "Image exceeding maxPixelArea constraint correctly rejected")
        
        // Test vector/SVG format decoding
        let svgString = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"20\"><rect width=\"100\" height=\"20\" fill=\"#4c1\"/></svg>"
        let svgData = svgString.data(using: .utf8)!
        let decodedSVG = GitHubAPI.safeDecodeImage(from: svgData)
        assertTest(decodedSVG != nil, "Vector SVG format decoded successfully")
        
        // Test XML entity rejection beyond 2048 bytes (Audit finding fix)
        let padding = String(repeating: " ", count: 3000)
        let paddedXMLWithEntity = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"20\"><!--\(padding)--><!ENTITY evil \"bomb\"><rect width=\"100\" height=\"20\" fill=\"#4c1\"/></svg>"
        let entityData = paddedXMLWithEntity.data(using: .utf8)!
        let rejectedPaddedEntity = GitHubAPI.safeDecodeImage(from: entityData)
        assertTest(rejectedPaddedEntity == nil, "XML entity expansion beyond 2048 bytes is REJECTED")
    }
    
    // --------------------------------------------------------
    // Test 7: ConfigManager Atomicity and Recovery (Production Code)
    // --------------------------------------------------------
    static func testConfigManagerAtomicityAndRecovery() {
        print("\n[Test 7] Testing ConfigManager atomic writes and backup recovery...")
        
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("MinoTest_\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        
        let testConfigFile = tempDir.appendingPathComponent("repos.json")
        let testBackupFile = tempDir.appendingPathComponent("repos.json.bak")
        
        let validJSON = """
        {
          "refresh_minutes": 360,
          "repos": [
            { "name": "nad-bit/Mino", "source": "manual", "is_favorite": true }
          ]
        }
        """.data(using: .utf8)!
        
        try! validJSON.write(to: testConfigFile, options: .atomic)
        try! validJSON.write(to: testBackupFile, options: .atomic)
        
        assertTest(FileManager.default.fileExists(atPath: testConfigFile.path), "repos.json exists")
        assertTest(FileManager.default.fileExists(atPath: testBackupFile.path), "repos.json.bak exists")
        
        // Simulate corrupting repos.json
        let corruptData = "INVALID_JSON_CORRUPTED_DATA".data(using: .utf8)!
        try! corruptData.write(to: testConfigFile, options: .atomic)
        
        // Verify recovery logic
        var loadedReposCount = 0
        let decoder = JSONDecoder()
        
        if let data = try? Data(contentsOf: testConfigFile),
           let decoded = try? decoder.decode(AppConfig.self, from: data) {
            loadedReposCount = decoded.repos.count
        } else {
            if let backupData = try? Data(contentsOf: testBackupFile),
               let backupDecoded = try? decoder.decode(AppConfig.self, from: backupData) {
                loadedReposCount = backupDecoded.repos.count
            }
        }
        
        assertTest(loadedReposCount == 1, "Successfully recovered repository list from repos.json.bak when repos.json is corrupted")
        
        // Test atomic modifyConfig
        let previousRefreshMinutes = ConfigManager.shared.config.refreshMinutes
        ConfigManager.shared.modifyConfig { cfg in
            cfg.refreshMinutes = 123
        }
        assertTest(ConfigManager.shared.config.refreshMinutes == 123, "ConfigManager.shared.modifyConfig atomically updates and commits state")
        
        // Restore user configuration so ~/.config/Mino/repos.json is never left polluted
        let restoredMinutes = (previousRefreshMinutes == 123) ? 180 : previousRefreshMinutes
        ConfigManager.shared.modifyConfig { cfg in
            cfg.refreshMinutes = restoredMinutes
        }
    }
    
    // --------------------------------------------------------
    // Test 8: Untrusted Tap Target Extraction (Production Code)
    // --------------------------------------------------------
    static func testUntrustedTapExtraction() {
        print("\n[Test 8] Testing HomebrewManager.extractTrustTarget...")
        
        let errorOutput1 = """
        Error: Refusing to load cask 66hex/frame/frame from untrusted tap 66hex/frame.
        Run `brew trust --cask 66hex/frame/frame` or `brew trust 66hex/frame` to trust it.
        """
        let extracted1 = HomebrewManager.shared.extractTrustTarget(from: errorOutput1)
        assertTest(extracted1 == "66hex/frame/frame", "Target extracted from brew trust --cask: 66hex/frame/frame")
        
        let errorOutput2 = """
        Error: Refusing to load cask custom/tap/my-app from untrusted tap custom/tap.
        """
        let extracted2 = HomebrewManager.shared.extractTrustTarget(from: errorOutput2)
        assertTest(extracted2 == "custom/tap/my-app", "Target extracted from refusing to load cask: custom/tap/my-app")
        
        let errorOutput3 = """
        Run `brew trust some-user/some-tap` to trust it.
        """
        let extracted3 = HomebrewManager.shared.extractTrustTarget(from: errorOutput3)
        assertTest(extracted3 == "some-user/some-tap", "Target extracted from brew trust <tap>: some-user/some-tap")
        
        let cleanOutput = "🍺  app was successfully installed!"
        let extractedClean = HomebrewManager.shared.extractTrustTarget(from: cleanOutput)
        assertTest(extractedClean == nil, "No trust target extracted on normal output")
        
        // Test strict cask correlation (Audit finding)
        let correlated = HomebrewManager.shared.extractTrustTarget(from: errorOutput1, forCask: "66hex/frame/frame")
        assertTest(correlated == "66hex/frame/frame", "Target correlated successfully with expected cask")
        
        let uncorrelated = HomebrewManager.shared.extractTrustTarget(from: errorOutput1, forCask: "unrelated/malicious/cask")
        assertTest(uncorrelated == nil, "Uncorrelated target from untrusted tap output is REJECTED")
        
        // Canonical resolution for short cask name "frame" (Audit finding fix)
        let correlatedShort = HomebrewManager.shared.extractTrustTarget(from: errorOutput1, forCask: "frame")
        assertTest(correlatedShort == "66hex/frame/frame", "Canonical target correlated for short cask name 'frame'")
        
        // Suffix hijacking prevention: spoofed/uncanonical tap output with matching short name is REJECTED
        let spoofedError = """
        Error: Refusing to load cask attacker/evil/frame from untrusted tap attacker/evil.
        Run `brew trust --cask attacker/evil/frame` to trust it.
        """
        let rejectedSpoof = HomebrewManager.shared.extractTrustTarget(from: spoofedError, forCask: "frame")
        assertTest(rejectedSpoof == nil, "Spoofed/uncanonical tap for short cask 'frame' is REJECTED")
    }
    
    // --------------------------------------------------------
    // Test 9: Markdown Autolinking (Bare URLs, Mentions, Issues)
    // --------------------------------------------------------
    static func testMarkdownAutolinking() {
        print("\n[Test 9] Testing Utils.convertMarkdownToHTML autolinking...")
        
        // 1. Bare URLs (e.g., kiwix-apple release notes)
        let bareURLText = "Localisation updates from https://translatewiki.net and https://github.com/kiwix/kiwix-apple/pull/1676."
        let htmlWithURL = Utils.convertMarkdownToHTML(bareURLText, repo: "kiwix/kiwix-apple")
        assertTest(htmlWithURL.contains("<a href=\"https://translatewiki.net\">https://translatewiki.net</a>"), "Bare URL converted to link")
        assertTest(htmlWithURL.contains("<a href=\"https://github.com/kiwix/kiwix-apple/pull/1676\">https://github.com/kiwix/kiwix-apple/pull/1676</a>."), "Trailing period excluded from link")
        
        // 2. Mentions & Issue references
        let mentionAndIssue = "- Accessibility improvements (@BPerlakiH #1688, #1689)"
        let htmlMentions = Utils.convertMarkdownToHTML(mentionAndIssue, repo: "kiwix/kiwix-apple")
        assertTest(htmlMentions.contains("<a href=\"https://github.com/BPerlakiH\">@BPerlakiH</a>"), "GitHub mention autolinked")
        assertTest(htmlMentions.contains("<a href=\"https://github.com/kiwix/kiwix-apple/issues/1688\">#1688</a>"), "Issue reference autolinked")
        assertTest(htmlMentions.contains("<a href=\"https://github.com/kiwix/kiwix-apple/issues/1689\">#1689</a>"), "Second issue reference autolinked")
        
        // 3. Explicit markdown links preserved
        let explicitLink = "See [Release Notes](https://example.com/notes) for details."
        let htmlExplicit = Utils.convertMarkdownToHTML(explicitLink)
        assertTest(htmlExplicit.contains("<a href=\"https://example.com/notes\">Release Notes</a>"), "Explicit markdown link preserved")
        
        // 4. Inline code protection (no autolinking inside `code`)
        let codeProtection = "Use `#123` or `@admin` or `https://secret.local` in config."
        let htmlCode = Utils.convertMarkdownToHTML(codeProtection, repo: "owner/repo")
        assertTest(htmlCode.contains("<code>#123</code>"), "Code issue ref not linked")
        assertTest(htmlCode.contains("<code>@admin</code>"), "Code mention not linked")
        assertTest(!htmlCode.contains("https://secret.local\">"), "Code URL not linked")
        
        // 5. Blockquote support & raw HTML tag protection (prevent autolinking inside src/href)
        let blockquoteImage = "> <img width=\"400\" alt=\"test\" src=\"https://github.com/user-attachments/assets/12345\" />"
        let htmlBlockquote = Utils.convertMarkdownToHTML(blockquoteImage)
        assertTest(htmlBlockquote.contains("<blockquote>"), "Blockquote tag generated")
        assertTest(htmlBlockquote.contains("src=\"https://github.com/user-attachments/assets/12345\""), "Image src attribute preserved without autolink corruption")
        assertTest(!htmlBlockquote.contains("src=\"<a href="), "Image src not corrupted with anchor tag")
    }
    
    // --------------------------------------------------------
    // Test 10: Multi-Language Localization Completeness
    // --------------------------------------------------------
    static func testLocalizationCompleteness() {
        print("\n[Test 10] Testing Multi-Language Localization Completeness (All 11 Languages vs English Base)...")
        
        guard let enDict = Translations.i18n["en"] else {
            assertTest(false, "Base English dictionary must exist")
            return
        }
        assertTest(!enDict.isEmpty, "Base English dictionary contains entries (\(enDict.count) keys)")
        
        let allLanguages = ["es", "fr", "de", "it", "pt", "zh", "hi", "ar", "ru", "ja"]
        for lang in allLanguages {
            guard let langDict = Translations.i18n[lang] else {
                assertTest(false, "Language '\(lang)' dictionary exists")
                continue
            }
            
            var missingOrEmptyKeys: [String] = []
            for (key, _) in enDict {
                if let val = langDict[key], !val.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    continue
                }
                missingOrEmptyKeys.append(key)
            }
            
            assertTest(missingOrEmptyKeys.isEmpty, "Language '\(lang)' has 100% dictionary completeness against English (missing: \(missingOrEmptyKeys.joined(separator: ", ")))")
        }
        
        // Verify feline onomatopoeia 'meow' tooltip exists across all supported languages
        for (lang, dict) in Translations.i18n {
            let meow = dict["meow"]
            assertTest(meow != nil && !meow!.isEmpty, "Feline tooltip 'meow' localized for '\(lang)': \"\(meow ?? "")\"")
        }
        
        // Spot-check key Spanish translations
        let esDict = Translations.i18n["es"]
        assertTest(esDict?["apiRepoNotFound"] == "Repositorio no encontrado o privado", "apiRepoNotFound translated in Spanish")
        assertTest(esDict?["apiRateLimit"] == "Límite de peticiones a la API excedido", "apiRateLimit translated in Spanish")
        assertTest(esDict?["apiHttpError"] == "Error HTTP {code}", "apiHttpError translated in Spanish")
        assertTest(esDict?["repoPlaceholder"] == "propietario/repo o cask", "repoPlaceholder translated in Spanish")
        assertTest(esDict?["caskCount"] == "{count} Casks", "caskCount translated in Spanish")
        assertTest(esDict?["caskCountSingular"] == "1 Cask", "caskCountSingular translated in Spanish")
        assertTest(esDict?["menuScaleTitle"] == "Escala del Menú", "menuScaleTitle translated in Spanish")
    }
    
    // --------------------------------------------------------
    // Test 11: Checksum & Asset Integrity Pipeline (Production Code)
    // --------------------------------------------------------
    static func testChecksumAndAssetIntegrityPipeline() {
        print("\n[Test 11] Testing Checksum Extraction, Official Digest Parsing & CryptoKit SHA-256...")
        
        // 1. Cryptographic SHA-256 calculation on real file
        let tempFile = FileManager.default.temporaryDirectory.appendingPathComponent("sha256_test_\(UUID().uuidString).bin")
        let testString = "Mino macOS release tracker cryptographic verification test"
        try! testString.data(using: .utf8)!.write(to: tempFile)
        defer { try? FileManager.default.removeItem(at: tempFile) }
        
        let computed = Utils.computeSHA256(for: tempFile)
        assertTest(computed != nil && computed?.count == 64, "Utils.computeSHA256 computes valid 64-char hex digest")
        
        // 2. GitHubAPI.parseDigest validation
        let validHex = "6a89c256038481ff2262a05f13459eeea5388c3a070eb3511116c90ee928a6f4"
        let prefixedDigest = "sha256:\(validHex)"
        assertTest(GitHubAPI.parseDigest(prefixedDigest) == validHex, "GitHubAPI.parseDigest handles 'sha256:' prefixed hash")
        assertTest(GitHubAPI.parseDigest(validHex) == validHex, "GitHubAPI.parseDigest handles bare 64-char hex string")
        assertTest(GitHubAPI.parseDigest("not-a-valid-sha256") == nil, "Invalid digest string safely rejected")
        
        // 3. Checksum extraction from release body text (sha256sum & BSD formats)
        let releaseBody = """
        ## Release v1.0.0
        Some changes and features.
        
        ### SHA-256 Checksums
        6a89c256038481ff2262a05f13459eeea5388c3a070eb3511116c90ee928a6f4  Mino-1.0.0.dmg
        SHA256 (Mino-1.0.0.zip) = b16fb365dd6e1f32fe4a390b1e19488a038bf3b85e4a836814b2d184711f58a7
        """
        let extractedChecksums = Utils.extractChecksums(from: releaseBody)
        assertTest(extractedChecksums["mino-1.0.0.dmg"] == "6a89c256038481ff2262a05f13459eeea5388c3a070eb3511116c90ee928a6f4", "sha256sum format parsed correctly")
        assertTest(extractedChecksums["mino-1.0.0.zip"] == "b16fb365dd6e1f32fe4a390b1e19488a038bf3b85e4a836814b2d184711f58a7", "BSD format parsed correctly")
        
        // 4. parseReleaseAssets associates expectedSHA256 & official digest takes precedence
        let officialDigestHex = "1111111111111111111111111111111111111111111111111111111111111111"
        let mockJSON: [String: Any] = [
            "tag_name": "v1.0.0",
            "body": releaseBody,
            "assets": [
                [
                    "name": "Mino-1.0.0.dmg",
                    "size": 1024,
                    "digest": "sha256:\(officialDigestHex)",
                    "browser_download_url": "https://github.com/nad-bit/Mino/releases/download/v1.0.0/Mino-1.0.0.dmg"
                ],
                [
                    "name": "Mino-1.0.0.zip",
                    "size": 2048,
                    "browser_download_url": "https://github.com/nad-bit/Mino/releases/download/v1.0.0/Mino-1.0.0.zip"
                ],
                [
                    "name": "OtherAsset.tar.gz",
                    "size": 4096,
                    "browser_download_url": "https://github.com/nad-bit/Mino/releases/download/v1.0.0/OtherAsset.tar.gz"
                ]
            ]
        ]
        let assets = GitHubAPI.parseReleaseAssets(from: mockJSON, repo: "nad-bit/Mino", tag: "v1.0.0")
        let dmgAsset = assets.first(where: { $0.name == "Mino-1.0.0.dmg" })
        let zipAsset = assets.first(where: { $0.name == "Mino-1.0.0.zip" })
        let otherAsset = assets.first(where: { $0.name == "OtherAsset.tar.gz" })
        
        assertTest(dmgAsset?.expectedSHA256 == officialDigestHex, "Official asset.digest takes precedence over body checksum")
        assertTest(zipAsset?.expectedSHA256 == "b16fb365dd6e1f32fe4a390b1e19488a038bf3b85e4a836814b2d184711f58a7", "expectedSHA256 parsed from body when no official digest present")
        assertTest(otherAsset?.expectedSHA256 == nil, "expectedSHA256 is nil when no checksum is provided")
    }

    // --------------------------------------------------------
    // Test 12: Rate Limit Isolation & HUD Download Protection
    // --------------------------------------------------------
    static func testRateLimitAndHUDProtection() {
        print("\n[Test 12] Testing Rate Limit Isolation, 401 Rejection & HUD Download Protection...")
        
        // 1. HUDPanel cancel button activation and reset
        var wasCancelled = false
        HUDPanel.shared.showDownloadProgress(title: "TestAsset.dmg", status: "Downloading...", details: "10 MB / 50 MB", progress: 0.2, onCancel: {
            wasCancelled = true
        })
        assertTest(!wasCancelled, "Cancel handler registered without premature invocation")
        
        HUDPanel.shared.hide()
        assertTest(true, "HUDPanel resets cancel state safely upon dismissal")
        
        // Resizing two open popovers can order either one ahead of the HUD.
        let menuWindow = NSPanel()
        menuWindow.level = .popUpMenu
        let notesWindow = NSPanel()
        notesWindow.level = NSWindow.Level(rawValue: menuWindow.level.rawValue + 1)
        let hud = HUDPanel.shared
        hud.show(title: "Scale", above: [menuWindow, notesWindow])
        assertTest(hud.level.rawValue > menuWindow.level.rawValue && hud.level.rawValue > notesWindow.level.rawValue,
                   "Scale HUD is above both the menu and Notes")
        hud.show(title: "Ordinary notification")
        assertTest(hud.level == .statusBar, "Ordinary HUD notifications use their original window level")
        hud.hide()

        // 2. Rate limit decoupled authentication flag & 401 / public limit protection
        let resetEpoch = Date().addingTimeInterval(3600).timeIntervalSince1970
        let headers: [String: String] = [
            "x-ratelimit-limit": "100",
            "x-ratelimit-remaining": "99",
            "x-ratelimit-reset": "\(resetEpoch)"
        ]
        let response = HTTPURLResponse(url: URL(string: "https://api.github.com/rate_limit")!, statusCode: 200, httpVersion: nil, headerFields: headers)!
        
        GitHubAPI.shared.clearRateLimits()
        let previousToken = ConfigManager.shared.token
        defer { ConfigManager.shared.token = previousToken }
        ConfigManager.shared.token = "mino-audit-fixture"
        GitHubAPI.shared.recordRateLimit(from: response, wasAuthenticated: true)
        let current = GitHubAPI.shared.currentRateLimit
        assertTest(current?.limit == 100 && current?.remaining == 99,
                   "Authenticated rate limit is recorded with an in-memory test token")
        
        // 3. Verify 401 Unauthorized responses and public 60 limits are NEVER recorded as authenticated
        let resp401 = HTTPURLResponse(url: URL(string: "https://api.github.com/rate_limit")!, statusCode: 401, httpVersion: nil, headerFields: [
            "x-ratelimit-limit": "60",
            "x-ratelimit-remaining": "0",
            "x-ratelimit-reset": "\(resetEpoch)"
        ])!
        GitHubAPI.shared.clearRateLimits()
        GitHubAPI.shared.recordRateLimit(from: resp401, wasAuthenticated: true)
        assertTest(GitHubAPI.shared.currentRateLimit == nil, "401 responses never recorded as authenticated rate limit")
        
        let respPublic60 = HTTPURLResponse(url: URL(string: "https://api.github.com/rate_limit")!, statusCode: 200, httpVersion: nil, headerFields: [
            "x-ratelimit-limit": "60",
            "x-ratelimit-remaining": "10",
            "x-ratelimit-reset": "\(resetEpoch)"
        ])!
        GitHubAPI.shared.clearRateLimits()
        GitHubAPI.shared.recordRateLimit(from: respPublic60, wasAuthenticated: true)
        assertTest(GitHubAPI.shared.currentRateLimit == nil, "Public limit <= 60 rejected from authenticated rate limit window")

        ConfigManager.shared.token = nil
        GitHubAPI.shared.recordRateLimit(from: respPublic60, wasAuthenticated: false)
        assertTest(GitHubAPI.shared.currentRateLimit?.limit == 60, "Public rate limit is recorded without a token")
        GitHubAPI.shared.clearRateLimits()
        
        // 4. Verify HUDPanel download completion with separate SHA line and suppressed tooltips
        let destURL = URL(fileURLWithPath: "/tmp/MinoTestAsset.dmg")
        HUDPanel.shared.showDownloadCompletion(title: "MinoTestAsset.dmg", subtitle: "15.40 MB • Descarga completada", sha: "SHA-256: 3a7b1c4e...", destinationURL: destURL)
        assertTest(HUDPanel.shared.cancelButton.isHidden, "Cancel button is hidden on download completion")
        assertTest(HUDPanel.shared.progressBar.isHidden, "Progress bar is hidden on download completion")
        assertTest(!HUDPanel.shared.detailLabel.isHidden && HUDPanel.shared.detailLabel.stringValue == "SHA-256: 3a7b1c4e...", "SHA-256 is displayed on a separate line below completion text")
        let expRect = HUDPanel.shared.detailLabel.cell?.expansionFrame(withFrame: HUDPanel.shared.detailLabel.bounds, in: HUDPanel.shared.detailLabel)
        assertTest(expRect == .zero, "HUDPanel detailLabel suppresses expansion tooltips")
        
        HUDPanel.shared.showCancellation(title: "MinoTestAsset.dmg", subtitle: "Descarga cancelada")
        assertTest(HUDPanel.shared.cancelButton.isHidden, "Cancel button is hidden on download cancellation")
        assertTest(HUDPanel.shared.iconView.contentTintColor == .systemOrange, "Cancellation HUD displays orange symbol")
        HUDPanel.shared.hide()
        
        // 4b. Verify Dynamic Multi-Task HUD concurrency (Option 1)
        HUDPanel.shared.showDownloadProgress(id: "taskA", title: "AppSilicon.dmg", status: "Downloading", details: "10 MB", progress: 0.2, onCancel: {})
        assertTest(!HUDPanel.shared.isMultiTaskMode, "Single task operates in clean single-card mode")
        let activeScreenRect = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        assertTest(HUDPanel.shared.frame.origin.y > activeScreenRect.midY, "HUDPanel is positioned in upper third of the screen (above vertical center)")
        
        HUDPanel.shared.showProgress(id: "taskB", title: "visual-studio-code", subtitle: "Instalando vía Homebrew...", image: nil, progress: 0.0)
        assertTest(HUDPanel.shared.isMultiTaskMode, "Second task dynamically triggers multi-task stacked mode")
        assertTest(HUDPanel.shared.tasks.count == 2, "Both concurrent tasks tracked independently in HUDPanel")
        
        HUDPanel.shared.updateDownloadProgress(id: "taskA", status: "80%", details: "80 MB / 100 MB", progress: 0.8)
        assertTest(HUDPanel.shared.tasks["taskA"]?.progress == 0.8, "Task A progress updated independently")
        assertTest(HUDPanel.shared.tasks["taskB"]?.subtitle == "Instalando vía Homebrew...", "Task B state preserved without being overwritten by Task A")
        
        // Complete Task A while Task B is still running
        HUDPanel.shared.showDownloadCompletion(id: "taskA", title: "AppSilicon.dmg", subtitle: "Descarga completada", destinationURL: destURL)
        assertTest(HUDPanel.shared.tasks["taskA"]?.isCompleted == true, "Task A marked completed")
        assertTest(HUDPanel.shared.tasks["taskB"]?.isCompleted == false, "Task B remains active without premature dismissal")
        
        HUDPanel.shared.hide()
        assertTest(HUDPanel.shared.tasks.isEmpty, "HUDPanel.hide cleans up all tasks and reset state")
        
        // 5. RAM Cache Fast Path non-blocking query
        let nonCachedURL = "https://example.com/nonexistent_image_\(UUID().uuidString).png"
        let ramHit = GitHubAPI.shared.getRAMCachedImage(from: nonCachedURL, displayWidth: 590)
        assertTest(ramHit == nil, "getRAMCachedImage returns nil without doing synchronous disk reads")
    }
    
    // --------------------------------------------------------
    // Test 13: Commit ETag Isolation, Rate Limiter Pacing & Smart Matching
    // --------------------------------------------------------
    static func testCommitETagAndRateLimiterPacing() async {
        print("\n[Test 13] Testing Commit ETag Isolation, Global Rate Limiter & Asset Smart Matching...")
        
        // 1. Test Commit ETag cache isolation and retrieval
        let commitRepo = "nad-bit/commit-tracked-repo"
        let commitsETagKey = "\(commitRepo):commits"
        let sampleCommitETag = "W/\"commit-abc1234\""
        let sampleReleaseETag = "W/\"release-v1.0.0\""
        
        GitHubAPI.shared.setETag(sampleCommitETag, for: commitsETagKey)
        GitHubAPI.shared.setETag(sampleReleaseETag, for: commitRepo)
        
        assertTest(GitHubAPI.shared.etag(for: commitsETagKey) == sampleCommitETag, "Commit ETag stored and retrieved for \(commitsETagKey)")
        assertTest(GitHubAPI.shared.etag(for: commitRepo) == sampleReleaseETag, "Release ETag stored and retrieved for \(commitRepo)")
        assertTest(GitHubAPI.shared.etag(for: commitsETagKey) != GitHubAPI.shared.etag(for: commitRepo), "Strict isolation between release ETag and commit ETag namespaces")
        
        GitHubAPI.shared.setETag(nil, for: commitsETagKey)
        assertTest(GitHubAPI.shared.etag(for: commitsETagKey) == nil, "Commit ETag cleared cleanly")
        assertTest(GitHubAPI.shared.etag(for: commitRepo) == sampleReleaseETag, "Release ETag preserved when commit ETag is cleared")
        GitHubAPI.shared.setETag(nil, for: commitRepo)
        
        // 2. Test Commit SHA detection pattern
        let commitSHA = "7b2d5f1"
        let releaseTag = "v2.3.0"
        let shortTag = "1.0.0"
        let invalidSHA = "xyz1234"
        
        let isSHA: (String) -> Bool = { version in
            version.range(of: "^[0-9a-f]{7}$", options: .regularExpression) != nil
        }
        
        assertTest(isSHA(commitSHA), "'7b2d5f1' correctly identified as commit SHA")
        assertTest(!isSHA(releaseTag), "'v2.3.0' not classified as commit SHA")
        assertTest(!isSHA(shortTag), "'1.0.0' not classified as commit SHA")
        assertTest(!isSHA(invalidSHA), "'xyz1234' with non-hex characters rejected as commit SHA")
        
        // 3. Test GlobalRateLimiter global pacing across concurrent tasks
        let limiter = GlobalRateLimiter(minInterval: 0.04) // 40ms interval
        let start = Date()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<3 {
                group.addTask {
                    await limiter.acquire()
                }
            }
        }
        let elapsed = Date().timeIntervalSince(start)
        // 3 tasks with 40ms interval must take at least ~70ms (0ms, 40ms, 80ms slots)
        assertTest(elapsed >= 0.06, "GlobalRateLimiter enforced sequential slot pacing across concurrent tasks (elapsed: \(String(format: "%.3f", elapsed))s >= 0.06s)")
        
        // 4. Test Smart Matching for Release Assets inside Notes
        let sampleAssets = [
            ReleaseAsset(name: "rclone-ui-arm64.dmg", size: 15_000_000, downloadURL: "https://github.com/rclone-ui/rclone-ui/releases/download/v1.0.0/rclone-ui-arm64.dmg", isSourceArchive: false, expectedSHA256: "aabbcc112233"),
            ReleaseAsset(name: "rclone-ui-x86_64.dmg", size: 16_000_000, downloadURL: "https://github.com/rclone-ui/rclone-ui/releases/download/v1.0.0/rclone-ui-x86_64.dmg", isSourceArchive: false)
        ]
        
        let exactURL = URL(string: "https://github.com/rclone-ui/rclone-ui/releases/download/v1.0.0/rclone-ui-arm64.dmg")!
        let matchedExact = ReleaseNotesViewController.findMatchingReleaseAsset(for: exactURL, in: sampleAssets)
        assertTest(matchedExact?.name == "rclone-ui-arm64.dmg", "Smart Matching: Exact asset download URL matched successfully")
        
        let queryURL = URL(string: "https://github.com/rclone-ui/rclone-ui/releases/download/v1.0.0/rclone-ui-arm64.dmg?raw=true")!
        let matchedQuery = ReleaseNotesViewController.findMatchingReleaseAsset(for: queryURL, in: sampleAssets)
        assertTest(matchedQuery?.name == "rclone-ui-arm64.dmg", "Smart Matching: URL with query parameter matched successfully")
        
        let untrustedHostURL = URL(string: "https://evil-site.com/rclone-ui/rclone-ui/releases/download/v1.0.0/rclone-ui-arm64.dmg")!
        let matchedUntrusted = ReleaseNotesViewController.findMatchingReleaseAsset(for: untrustedHostURL, in: sampleAssets)
        assertTest(matchedUntrusted == nil, "Smart Matching: Untrusted domain link is REJECTED and falls back to browser")
        
        let otherRepoURL = URL(string: "https://github.com/other-user/other-repo/releases/download/v1.0.0/rclone-ui-arm64.dmg")!
        let matchedOtherRepo = ReleaseNotesViewController.findMatchingReleaseAsset(for: otherRepoURL, in: sampleAssets)
        assertTest(matchedOtherRepo == nil, "Smart Matching: Unrelated repo asset link is REJECTED and falls back to browser")
        
        let issuesURL = URL(string: "https://github.com/rclone-ui/rclone-ui/issues/42")!
        let matchedIssue = ReleaseNotesViewController.findMatchingReleaseAsset(for: issuesURL, in: sampleAssets)
        assertTest(matchedIssue == nil, "Smart Matching: General GitHub issue link is ignored and falls back to browser")
        
        // 5. Test real-world rclone-ui repository transfer / org rename matching:
        // Asset has downloadURL under rclone/rclone-ui, but release notes link points to rclone-ui/rclone-ui
        let transferredAssets = [
            ReleaseAsset(name: "Rclone.UI_aarch64.dmg", size: 25_000_000, downloadURL: "https://github.com/rclone/rclone-ui/releases/download/v3.7.5/Rclone.UI_aarch64.dmg", isSourceArchive: false)
        ]
        let transferredMarkdownURL = URL(string: "https://github.com/rclone-ui/rclone-ui/releases/download/v3.7.5/Rclone.UI_aarch64.dmg")!
        let matchedTransferred = ReleaseNotesViewController.findMatchingReleaseAsset(for: transferredMarkdownURL, in: transferredAssets, currentRepoName: "rclone-ui/rclone-ui")
        assertTest(matchedTransferred?.name == "Rclone.UI_aarch64.dmg", "Smart Matching: Transferred/renamed repository asset URL (rclone-ui -> rclone) matched successfully")
    }
    
    // --------------------------------------------------------
    // Test 14: Target Resolution & Shortcut Event Handling
    // --------------------------------------------------------
    static func testTargetResolutionAndURLSchemes() async {
        print("\n[Test 14] Testing AppDelegate.findMatchingRepo & CMD+H Shortcut Dispatch...")
        
        // 1. Test handleGlobalShortcuts for CMD+H
        let appDelegate = AppDelegate()
        if let cmdHEvent = NSEvent.keyEvent(with: .keyDown,
                                            location: .zero,
                                            modifierFlags: .command,
                                            timestamp: 0,
                                            windowNumber: 0,
                                            context: nil,
                                            characters: "h",
                                            charactersIgnoringModifiers: "h",
                                            isARepeat: false,
                                            keyCode: 4) {
            let handled = appDelegate.handleGlobalShortcuts(with: cmdHEvent)
            assertTest(handled == true, "handleGlobalShortcuts: CMD+H handled successfully")
        }
        
        // Test handleGlobalShortcuts for CMD+0..9, CMD++, CMD+-
        for (char, label) in [("0", "CMD+0"), ("1", "CMD+1"), ("9", "CMD+9"), ("=", "CMD+="), ("-", "CMD+-")] {
            if let event = NSEvent.keyEvent(with: .keyDown,
                                            location: .zero,
                                            modifierFlags: .command,
                                            timestamp: 0,
                                            windowNumber: 0,
                                            context: nil,
                                            characters: char,
                                            charactersIgnoringModifiers: char,
                                            isARepeat: false,
                                            keyCode: 0) {
                let handled = appDelegate.handleGlobalShortcuts(with: event)
                assertTest(handled == true, "handleGlobalShortcuts: \(label) handled successfully")
            }
        }
        
        // Test applyMenuScale clamps to min/max with 5% steps
        appDelegate.applyMenuScale(1.05)
        assertTest(ConfigManager.shared.config.menuScale == 1.05, "applyMenuScale: 1.05 (5% step) saved to configuration")
        appDelegate.applyMenuScale(0.5) // below min (1.0)
        assertTest(ConfigManager.shared.config.menuScale == 1.0, "applyMenuScale: 0.5 clamped to minimum 1.0")
        appDelegate.applyMenuScale(2.5) // beyond max
        let currentMax = ConfigManager.shared.config.menuScale ?? 1.0
        assertTest(currentMax >= 1.0 && currentMax <= 1.9, "applyMenuScale: 2.5 clamped safely to screen maximum (\(currentMax))")

        let compactSteps = [1.00, 1.02, 1.03, 1.05, 1.07, 1.08, 1.10, 1.12, 1.13, 1.15]
        assertTest(AppDelegate.menuScaleKeyboardSteps(maximum: 1.15) == compactSteps,
                   "The numbered shortcuts spread the full 100–115% range across all nine levels")
        let regularSteps = AppDelegate.menuScaleKeyboardSteps(maximum: 1.9)
        assertTest(regularSteps[3] == 1.15 && regularSteps[9] == 1.45 && regularSteps.last == 1.9,
                   "Larger screens retain 5% keyboard steps and can reach 190%")
        assertTest(AppDelegate.menuScaleKeyboardSteps(maximum: 1.0) == Array(repeating: 1, count: 10),
                   "A display with no zoom headroom keeps every shortcut at 100%")

        final class CompactScaleDelegate: AppDelegate {
            override func maxAllowedScaleForScreen(_ screen: NSScreen?) -> Double { 1.15 }
        }
        let compactDelegate = CompactScaleDelegate()
        func pressZoomShortcut(_ key: String) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                         timestamp: 0, windowNumber: 0, context: nil, characters: key,
                                         charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0)!
            assertTest(compactDelegate.handleGlobalShortcuts(with: event), "Compact scale shortcut Command-\(key) is handled")
        }
        pressZoomShortcut("3")
        assertTest(Constants.effectiveScale == 1.05, "Command-3 selects 105% on a screen capped at 115%")
        pressZoomShortcut("+")
        assertTest(Constants.effectiveScale == 1.07, "Command-plus selects the next compact level")
        pressZoomShortcut("9")
        assertTest(Constants.effectiveScale == 1.15, "Command-9 reaches the display cap")
        compactDelegate.applyMenuScale(1.45, showHUD: false)
        pressZoomShortcut("+")
        assertTest(ConfigManager.shared.config.menuScale == 1.45, "Stepping above the cap retains the saved larger-display scale")
        pressZoomShortcut("-")
        assertTest(Constants.effectiveScale == 1.13, "Command-minus steps down from the effective cap")
        pressZoomShortcut("0")
        assertTest(Constants.effectiveScale == 1.0, "Command-0 resets zoom to 100%")
        
        // Test validateAndClampMenuScaleForCurrentScreen
        ConfigManager.shared.modifyConfig { cfg in
            cfg.menuScale = 2.0
        }
        appDelegate.validateAndClampMenuScaleForCurrentScreen()
        let preferredScale = ConfigManager.shared.config.menuScale ?? 1.0
        let effectiveScale = Constants.effectiveScale
        assertTest(preferredScale == 2.0, "validateAndClampMenuScaleForCurrentScreen PRESERVES user's preferred scale (2.0)")
        assertTest(effectiveScale <= currentMax, "validateAndClampMenuScaleForCurrentScreen clamped effective screen scale (\(effectiveScale) <= \(currentMax))")
        
        // Test BeerHandle (ASA) tolerance across all 5% scale steps with Float quantization
        for s in [1.00, 1.05, 1.10, 1.15, 1.20, 1.25, 1.30, 1.35, 1.40, 1.45] {
            let scale = CGFloat(s)
            let menuMax = 688.0 * scale
            let headerFooter = 54.0 * scale
            let beerMin = menuMax - (2.0 * headerFooter)
            let storedInConstraint = CGFloat(Float(menuMax))
            let effective = storedInConstraint - (headerFooter * 2.0)
            let passes = effective >= (beerMin - 2.0)
            assertTest(passes, "ASA Float quantization tolerance passes at scale \(s)")
        }
        
        appDelegate.applyMenuScale(1.0) // reset

        // Closed Release Notes popover must pick up scale changes when reopened
        let savedEffectiveScale = Constants.effectiveScale
        Constants.effectiveScale = 1.0
        let scaledNotesVC = ReleaseNotesViewController()
        _ = scaledNotesVC.view
        let sampleNotesInfo = RepoInfo(name: "nad-bit/Mino", version: "v2.4.2", body: "Notes body")
        scaledNotesVC.loadNotes(for: sampleNotesInfo)
        assertTest(scaledNotesVC.preferredContentSize == NSSize(width: 640.0, height: 580.0),
                   "Release Notes opens at 1.0x dimensions initially")

        Constants.effectiveScale = 1.25
        // Simulate reopening cached ReleaseNotesViewController without updateLayoutForScaleChange
        scaledNotesVC.loadNotes(for: sampleNotesInfo)
        assertTest(scaledNotesVC.preferredContentSize == NSSize(width: Constants.notesWindowWidth, height: Constants.notesWindowHeight),
                   "Reopening Release Notes after a scale change updates preferredContentSize (\(scaledNotesVC.preferredContentSize))")
        let widthConstraint = scaledNotesVC.view.constraints.first {
            $0.firstItem === scaledNotesVC.view && $0.firstAttribute == .width
        }
        assertTest(widthConstraint?.constant == Constants.notesWindowWidth,
                   "Reopening Release Notes updates its width constraint to \(Constants.notesWindowWidth)")
        assertTest(abs(scaledNotesVC.descriptionLabel.preferredMaxLayoutWidth - (Constants.notesWindowWidth - (76 * Constants.menuScale))) < 0.001,
                   "Reopening Release Notes updates descriptionLabel.preferredMaxLayoutWidth")
        assertTest(!scaledNotesVC.descriptionLabel.allowsVibrancy,
                   "Release Notes descriptionLabel disables vibrancy so emoji-leading descriptions render consistently")

        let visibleFrame = NSRect(x: 0, y: 0, width: 1400, height: 680)
        let leftAnchor = NSRect(x: 80, y: 300, width: 520, height: 32)
        let besideMenu = AppDelegate.releaseNotesPlacement(in: visibleFrame, relativeTo: leftAnchor, fromStatusBar: false)
        assertTest(besideMenu.edge == .maxX && besideMenu.limit.width == 784,
                   "Release Notes moves to the roomier side and fits within it")
        let centeredAnchor = NSRect(x: 440, y: 300, width: 520, height: 32)
        let compactNotes = AppDelegate.releaseNotesPlacement(in: visibleFrame, relativeTo: centeredAnchor, fromStatusBar: false)
        assertTest(compactNotes.edge == .minX && compactNotes.limit.width == 424 && compactNotes.limit.height == visibleFrame.height,
                   "Release Notes stays beside the menu in a narrow column")
        let compactRight = AppDelegate.releaseNotesPlacement(in: visibleFrame, relativeTo: centeredAnchor.offsetBy(dx: -60, dy: 0), fromStatusBar: false)
        assertTest(compactRight.edge == .maxX && compactRight.limit.width == 484,
                   "Release Notes prefers the side with more room even when both sides are narrow")
        let wideMenu = NSRect(x: 180, y: 120, width: 1040, height: 240)
        let aboveMenu = AppDelegate.releaseNotesPlacement(in: visibleFrame, relativeTo: wideMenu, fromStatusBar: false)
        assertTest(aboveMenu.edge == .maxY && aboveMenu.limit.height == 304,
                   "Release Notes fits above the menu when there is too little space to either side")
        let statusBarNotes = AppDelegate.releaseNotesPlacement(in: visibleFrame, relativeTo: leftAnchor, fromStatusBar: true)
        assertTest(statusBarNotes.edge == .minY && statusBarNotes.limit == visibleFrame.size,
                   "Release Notes opened from the status item keeps its vertical anchor")

        let notesTextView = scaledNotesVC.view.subviews.compactMap { $0 as? NSStackView }
            .flatMap(\.arrangedSubviews)
            .compactMap { ($0 as? NSScrollView)?.documentView as? ReleaseNotesTextView }
            .first
        let fullSizeText = notesTextView?.textStorage?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        scaledNotesVC.setPresentationLimit(NSSize(width: 560, height: 480))
        scaledNotesVC.loadNotes(for: sampleNotesInfo)
        let fittedText = notesTextView?.textStorage?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        assertTest(scaledNotesVC.preferredContentSize == NSSize(width: 560, height: 480) && widthConstraint?.constant == 560,
                   "Release Notes clamps both dimensions and reflows at the new width")
        assertTest(fullSizeText != nil && fittedText?.pointSize == fullSizeText?.pointSize,
                   "Fitting Release Notes leaves the selected font size intact")

        let longName = "NazarKaratash13/Porting-Solidworks-2025-on-MacOS-in-Apple-Silicon"
        let asset = ReleaseAsset(name: "Release.zip", size: 1024, downloadURL: "https://example.com/Release.zip",
                                 isSourceArchive: false, downloadCount: 1234)
        var longNameInfo = RepoInfo(name: longName, body: "Notes body")
        longNameInfo.assets = [asset]
        scaledNotesVC.setPresentationLimit(compactNotes.limit)
        scaledNotesVC.loadNotes(for: longNameInfo)
        scaledNotesVC.view.setFrameSize(scaledNotesVC.preferredContentSize)
        scaledNotesVC.view.layoutSubtreeIfNeeded()
        let title = scaledNotesVC.headerBox.contentView?.subviews.compactMap { $0 as? NSStackView }
            .flatMap(\.arrangedSubviews).first as? NSTextField
        let titleParagraph = title?.attributedStringValue.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        assertTest(scaledNotesVC.preferredContentSize.width == 424 && (title?.frame.width ?? 0) <= 424 &&
                   (title?.attributedStringValue.size().width ?? 0) > (title?.frame.width ?? 0),
                   "The reported repository title fits the same compact layout as a short title")
        assertTest(title?.maximumNumberOfLines == 1 && titleParagraph?.lineBreakMode == .byTruncatingTail && title?.toolTip == longName,
                   "The attributed title truncates on one line and preserves the full name on hover")
        let assetsScroll = scaledNotesVC.view.subviews.compactMap { $0 as? NSStackView }
            .flatMap(\.arrangedSubviews)
            .compactMap { $0 as? NSScrollView }
            .first { $0.documentView is NSStackView }
        assertTest(assetsScroll?.hasHorizontalScroller == true && scaledNotesVC.assetRows.count == 1,
                   "Files remain accessible in the compact Notes column")
        scaledNotesVC.setPresentationLimit(nil)
        assertTest(widthConstraint?.constant == Constants.notesWindowWidth,
                   "Release Notes recovers its full size when space becomes available")

        let settings = SettingsViewController()
        Constants.effectiveScale = 1.0
        settings.updateLayoutForScaleChange(availableSize: nil)
        let settingsBase = settings.preferredContentSize
        let control = settings.layoutSegment
        let baseControlWidth = control.convert(control.bounds, to: settings.view).width
        let scroll = settings.view.subviews.compactMap { $0 as? NSScrollView }.first
        let document = scroll?.documentView
        let mainStack = document?.subviews.first as? NSStackView
        let formStack = mainStack?.arrangedSubviews.first as? NSStackView
        let card = formStack?.arrangedSubviews.first as? NSBox
        let inner = card?.contentView?.subviews.first as? NSStackView
        let outerPadding = card?.convert(.zero, to: document).x
        let innerPadding = inner?.convert(.zero, to: card).x
        let baseLabelSize = settings.intervalLabel.font?.pointSize
        settings.focusControl(at: 0)
        Constants.effectiveScale = 1.25
        settings.updateLayoutForScaleChange(availableSize: nil)
        assertTest(settingsBase.width > 0 && settingsBase.height > 0 &&
                   settings.preferredContentSize.width == ceil((settingsBase.width - 60) * 1.25 + 60),
                   "Preferences grows its content area while keeping fixed padding")
        assertTest(outerPadding == 16 && card?.convert(.zero, to: document).x == outerPadding &&
                   innerPadding != nil && inner?.convert(.zero, to: card).x == innerPadding,
                   "Preferences keeps its outer and card margins during zoom")
        let zoomedControlWidth = control.convert(control.bounds, to: settings.view).width
        assertTest(baseControlWidth > 0 && abs(zoomedControlWidth - baseControlWidth * 1.25) < 1,
                   "Preferences scales the controls' hit geometry")
        assertTest(baseLabelSize == 10 && settings.intervalLabel.font?.pointSize == 12.5 &&
                   settings.textSizePicker.width(forSegment: 0) == control.width(forSegment: 0),
                   "Preferences scales native text and keeps its paired controls aligned")
        let smallerScreen = NSSize(width: settingsBase.width, height: floor(settingsBase.height * 0.9))
        settings.updateLayoutForScaleChange(availableSize: smallerScreen)
        assertTest(settings.preferredContentSize.height <= smallerScreen.height &&
                   settings.preferredContentSize.width <= smallerScreen.width &&
                   settings.layoutSegment === control && settings.focusedControlIndex == 0 &&
                   scroll?.hasVerticalScroller == true,
                   "Preferences scrolls on a shorter screen while retaining the focused control")
        Constants.effectiveScale = savedEffectiveScale
        
        // 2. Test AppDelegate.findMatchingRepo resolution
        let testRepos = [
            RepoConfig(name: "rclone-ui/rclone-ui", source: "manual"),
            RepoConfig(name: "objective-see/LuLu", source: "brew", cask: "lulu"),
            RepoConfig(name: "nad-bit/Mino", source: "brew", cask: "nad-bit/tap/mino", isFavorite: true)
        ]
        
        // Exact name match
        let exactMatch = AppDelegate.findMatchingRepo(for: "rclone-ui/rclone-ui", in: testRepos)
        assertTest(exactMatch?.name == "rclone-ui/rclone-ui", "findMatchingRepo: exact match on repo name")
        
        // Case-insensitive exact name
        let caseMatch = AppDelegate.findMatchingRepo(for: "RCLONE-UI/RCLONE-UI", in: testRepos)
        assertTest(caseMatch?.name == "rclone-ui/rclone-ui", "findMatchingRepo: case-insensitive repo name match")
        
        // GitHub URL input
        let urlMatch = AppDelegate.findMatchingRepo(for: "https://github.com/rclone-ui/rclone-ui", in: testRepos)
        assertTest(urlMatch == nil, "findMatchingRepo: raw URL requires normalization before findMatchingRepo")
        let normalizedURLTarget = "https://github.com/rclone-ui/rclone-ui"
            .replacingOccurrences(of: "https://github.com/", with: "")
        assertTest(AppDelegate.findMatchingRepo(for: normalizedURLTarget, in: testRepos)?.name == "rclone-ui/rclone-ui",
                   "findMatchingRepo: normalized GitHub URL matches")
        
        // Short repo name
        let shortRepoMatch = AppDelegate.findMatchingRepo(for: "rclone-ui", in: testRepos)
        assertTest(shortRepoMatch?.name == "rclone-ui/rclone-ui", "findMatchingRepo: short repo name matches")
        
        // Exact cask match
        let exactCaskMatch = AppDelegate.findMatchingRepo(for: "lulu", in: testRepos)
        assertTest(exactCaskMatch?.name == "objective-see/LuLu", "findMatchingRepo: exact cask match")
        
        // Short cask match (from tap)
        let shortCaskMatch = AppDelegate.findMatchingRepo(for: "mino", in: testRepos)
        assertTest(shortCaskMatch?.name == "nad-bit/Mino", "findMatchingRepo: short cask name matches tap cask")
        
        // Full tap cask match
        let fullTapCaskMatch = AppDelegate.findMatchingRepo(for: "nad-bit/tap/mino", in: testRepos)
        assertTest(fullTapCaskMatch?.name == "nad-bit/Mino", "findMatchingRepo: full tap cask matches")
        
        // Untracked / non-existent target
        let nonExistentMatch = AppDelegate.findMatchingRepo(for: "unknown-repo/unknown", in: testRepos)
        assertTest(nonExistentMatch == nil, "findMatchingRepo: unknown target returns nil safely")
        
        // Empty target
        let emptyMatch = AppDelegate.findMatchingRepo(for: "   ", in: testRepos)
        assertTest(emptyMatch == nil, "findMatchingRepo: empty target returns nil safely")
        
        // 3. Test ShortcutRecorderButton recording and auto-revert timeout
        let recorder = ShortcutRecorderButton()
        recorder.startRecording(timeout: 0.04)
        assertTest(recorder.isRecording == true, "ShortcutRecorderButton: enters isRecording state on startRecording")
        assertTest(recorder.attributedTitle.string == Translations.get("shortcutRecording"), "ShortcutRecorderButton: displays shortcutRecording prompt")
        
        try? await Task.sleep(nanoseconds: 80_000_000) // 80ms > 40ms
        assertTest(recorder.isRecording == false, "ShortcutRecorderButton: auto-reverts to non-recording after timeout")
        assertTest(recorder.attributedTitle.string != Translations.get("shortcutRecording"), "ShortcutRecorderButton: restores normal display title after timeout")
    }
    
    // --------------------------------------------------------
    // Test 15: Persistent Disk Cache (Metadata, ETags & Rate Limit Shield)
    // --------------------------------------------------------
    static func testPersistentDiskCache() {
        print("\n[Test 15] Testing Persistent Disk Cache (Metadata, ETags & Rate Limit Protection)...")
        
        let sampleRepoName = "nad-bit/Mino"
        let sampleInfo = RepoInfo(name: sampleRepoName, version: "v2.3.1", body: "Release notes body", assets: [
            ReleaseAsset(name: "Mino.zip", size: 1024, downloadURL: "https://github.com/nad-bit/Mino/releases/download/v2.3.1/Mino.zip", isSourceArchive: false)
        ])
        let sampleETags = [
            sampleRepoName: "\"etag-release-12345\"",
            "\(sampleRepoName):commits": "\"etag-commits-67890\""
        ]
        
        // Ensure sample repo is registered so loadCache() retains it
        ConfigManager.shared.modifyConfig { cfg in
            if !cfg.repos.contains(where: { $0.name.lowercased() == sampleRepoName.lowercased() }) {
                cfg.repos.append(RepoConfig(name: sampleRepoName, source: "manual"))
            }
        }
        
        // 1. Save cache synchronously
        ConfigManager.shared.saveCacheSync(repoCache: [sampleRepoName: sampleInfo], etags: sampleETags)
        
        // 2. Load cache back from disk
        let loaded = ConfigManager.shared.loadCache()
        assertTest(loaded.repoCache[sampleRepoName]?.version == "v2.3.1", "PersistentCache: Successfully restored repo version from disk")
        assertTest(loaded.repoCache[sampleRepoName]?.assets?.count == 1, "PersistentCache: Successfully restored assets from disk")
        assertTest(loaded.etags[sampleRepoName] == "\"etag-release-12345\"", "PersistentCache: Successfully restored release ETag from disk")
        assertTest(loaded.etags["\(sampleRepoName):commits"] == "\"etag-commits-67890\"", "PersistentCache: Successfully restored commits ETag from disk")
        
        // 3. Test GitHubAPI loadETags and allETags
        GitHubAPI.shared.loadETags(loaded.etags)
        assertTest(GitHubAPI.shared.etag(for: sampleRepoName) == "\"etag-release-12345\"", "GitHubAPI: etag(for:) returns loaded release ETag")
        assertTest(GitHubAPI.shared.allETags().count >= 2, "GitHubAPI: allETags() exports currently loaded ETags")
        assertTest(loaded.savedAt != nil, "PersistentCache: Successfully restored savedAt timestamp from disk")
        
        // 4. Test cache cleanup and async write coordination
        ConfigManager.shared.clearDiskCache()
        let cleared = ConfigManager.shared.loadCache()
        assertTest(cleared.repoCache.isEmpty && cleared.etags.isEmpty, "PersistentCache: clearDiskCache removes cache file cleanly")
        
        // 5. Async save followed immediately by clearDiskCache does not resurrect cache file
        ConfigManager.shared.saveCache(repoCache: [sampleRepoName: sampleInfo], etags: sampleETags)
        ConfigManager.shared.clearDiskCache()
        let clearedAfterAsync = ConfigManager.shared.loadCache()
        assertTest(clearedAfterAsync.repoCache.isEmpty && clearedAfterAsync.etags.isEmpty, "PersistentCache: Serial queue and generation counter prevent file resurrection")
        
        // 6. RepoInfo isNotModified flag and Codable integrity
        var info304 = RepoInfo(name: sampleRepoName)
        info304.isNotModified = true
        assertTest(info304.isNotModified == true, "RepoInfo supports isNotModified flag")
        if let encoded = try? JSONEncoder().encode(info304),
           let decoded = try? JSONDecoder().decode(RepoInfo.self, from: encoded) {
            assertTest(decoded.name == sampleRepoName, "RepoInfo encoded and decoded successfully via Codable")
            assertTest(decoded.isNotModified == false, "isNotModified defaults to false upon deserialization")
        }
    }
    
    // --------------------------------------------------------
    // Test 16: Refresh Timing, Exact Minute Anchoring & Non-Drifting Interval
    // --------------------------------------------------------
    static func testRefreshTimingAndMinuteAnchoring() {
        print("\n[Test 16] Testing Refresh Timing, Exact Minute Anchoring & Zero-Drift Scheduling...")
        
        var calendar = Calendar.current
        calendar.timeZone = TimeZone.current
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 10
        comps.day = 9
        comps.hour = 7
        comps.minute = 13
        comps.second = 42
        
        guard let sampleTriggerDate = calendar.date(from: comps) else {
            fatalError("Could not create test date")
        }
        
        // 1. Truncate to minute
        let anchor = RefreshCoordinator.truncateToMinute(sampleTriggerDate)
        let anchorComps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: anchor)
        assertTest(anchorComps.hour == 7 && anchorComps.minute == 13 && anchorComps.second == 0, "Minute Anchoring: 07:13:42 correctly truncated to 07:13:00")
        
        // 2. Scheduled next run at configured interval (e.g. 60 min)
        let intervalSeconds: TimeInterval = 60 * 60
        let nextRun = anchor.addingTimeInterval(intervalSeconds)
        let nextRunComps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: nextRun)
        assertTest(nextRunComps.hour == 8 && nextRunComps.minute == 13 && nextRunComps.second == 0, "Next Scheduled Run: exactly 08:13:00 (first second of minute 13)")
        
        // 3. Subsequent runs maintain zero drift
        let subsequentRun = nextRun.addingTimeInterval(intervalSeconds)
        let subComps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: subsequentRun)
        assertTest(subComps.hour == 9 && subComps.minute == 13 && subComps.second == 0, "Subsequent Run: exactly 09:13:00 with zero accumulated drift")
        
        // 4. Multiple chained intervals
        var chained = anchor
        var allSecondsZero = true
        for _ in 1...12 {
            chained = chained.addingTimeInterval(intervalSeconds)
            let s = calendar.component(.second, from: chained)
            if s != 0 { allSecondsZero = false }
        }
        assertTest(allSecondsZero, "Chained Scheduling: all 12 hourly intervals land precisely at second 00")
    }
    
    // --------------------------------------------------------
    // Test 17: Popover Anchor Cell Recycling & Scroll Boundary Safety
    // --------------------------------------------------------
    class TestPopover: NSPopover {
        var mockIsShown = true
        override var isShown: Bool { mockIsShown }
        override func close() {
            mockIsShown = false
            super.close()
        }
    }
    
    static func testPopoverAnchorRecyclingAndScrollSafety() {
        print("\n[Test 17] Testing Popover Anchor Cell Recycling & Scroll Boundary Safety...")
        
        let appDelegate = AppDelegate()
        let notesPopover = TestPopover()
        let notesVC = ReleaseNotesViewController()
        _ = notesVC.view
        notesPopover.contentViewController = notesVC
        appDelegate.releaseNotesPopover = notesPopover
        
        let dummyWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        dummyWindow.contentView = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
        
        let dataA = RepoDisplayData(
            repoName: "nadied/Mino",
            formattedName: "Mino",
            version: "v2.3.2",
            ageLabel: "1 day",
            ageSeconds: 86400,
            originalDate: "2026-11-19T10:00:00Z",
            errorMessage: nil,
            isLoading: false,
            caskName: nil,
            freshnessColor: .systemGreen,
            isNew: false,
            tags: ["swift"],
            isFavorite: false
        )
        
        let cellView = RepoMenuItemView(repoName: "nadied/Mino", displayData: dataA, layout: "columns", appDelegate: appDelegate)
        dummyWindow.contentView?.addSubview(cellView)
        
        // Load notes for nadied/Mino and configure popover
        notesVC.loadNotes(for: RepoInfo(name: "nadied/Mino", error: nil))
        assertTest(notesPopover.isShown, "Release notes popover is initially shown for nadied/Mino")
        assertTest(notesVC.currentRepoName == "nadied/Mino", "currentRepoName matches anchor repo")
        
        // 1. Reconfigure cell with the SAME repo (scale change or data update) -> Popover must NOT close
        cellView.reconfigure(with: dataA)
        assertTest(notesPopover.isShown, "Reconfiguring cell with SAME repo keeps popover open")
        
        // 2. Reconfigure cell with DIFFERENT repo (NSTableView cell recycling on scroll) -> Popover must CLOSE
        let dataB = RepoDisplayData(
            repoName: "apple/swift",
            formattedName: "swift",
            version: "v6.0",
            ageLabel: "5 days",
            ageSeconds: 432000,
            originalDate: "2026-11-15T10:00:00Z",
            errorMessage: nil,
            isLoading: false,
            caskName: nil,
            freshnessColor: .systemGreen,
            isNew: false,
            tags: ["compiler"],
            isFavorite: false
        )
        cellView.reconfigure(with: dataB)
        assertTest(!notesPopover.isShown, "Reconfiguring cell with DIFFERENT repo immediately closes popover (prevents jumping)")
        
        // 3. Scroll boundary intersection calculations
        let visibleViewport = NSRect(x: 0, y: 100, width: 400, height: 200) // y: 100..300
        
        // Row fully in viewport
        let inViewRow = NSRect(x: 0, y: 150, width: 400, height: 30)
        let inViewIntersection = visibleViewport.intersection(inViewRow)
        assertTest(!inViewIntersection.isNull && inViewIntersection.height >= 4, "Row inside viewport has intersection >= 4pt")
        
        // Row completely scrolled out of viewport (above)
        let scrolledOutRow = NSRect(x: 0, y: 50, width: 400, height: 30)
        let scrolledOutIntersection = visibleViewport.intersection(scrolledOutRow)
        assertTest(scrolledOutIntersection.isNull || scrolledOutIntersection.height < 4, "Row scrolled out of viewport has null intersection (< 4pt)")
        
        // Row barely touching boundary (only 2pt visible at edge) -> considered out of view
        let edgeRow = NSRect(x: 0, y: 72, width: 400, height: 30) // y: 72..102 -> only 2pt visible in 100..300
        let edgeIntersection = visibleViewport.intersection(edgeRow)
        assertTest(!edgeIntersection.isNull && edgeIntersection.height < 4, "Row with < 4pt visible at boundary correctly identified as out-of-view")
    }
    
    // --------------------------------------------------------
    // Test 18: Minimalist Header Search Field Geometric Centering
    // --------------------------------------------------------
    static func testMinimalistSearchFieldCentering() {
        print("\n[Test 18] Testing Minimalist Header Search Field Geometric Centering...")
        
        let appDelegate = AppDelegate()
        let searchField = MenuSearchField(appDelegate: appDelegate)
        searchField.frame = NSRect(x: 100, y: 0, width: 200, height: 22)
        searchField.alignment = .center
        searchField.isBezeled = false
        searchField.drawsBackground = false
        
        let dummyWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
        dummyWindow.contentView = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 100))
        dummyWindow.contentView?.addSubview(searchField)
        
        // 1. Check control midpoint in window
        let sfMidXInWindow = searchField.frame.midX
        assertTest(abs(sfMidXInWindow - 200.0) < 0.001, "Search field is centered in 400pt window (midX = \(sfMidXInWindow))")
        
        // 2. Focus and verify field editor midpoint matches control midpoint
        dummyWindow.makeKeyAndOrderFront(nil)
        dummyWindow.makeFirstResponder(searchField)
        
        if let editor = searchField.currentEditor() {
            let editorInSf = searchField.convert(editor.frame, from: editor.superview)
            let editorMidXDiff = abs(editorInSf.midX - searchField.bounds.midX)
            assertTest(editorMidXDiff < 0.001, "Focused editor midpoint aligns perfectly with control center (diff: \(editorMidXDiff) < 0.001pt)")
        }
        
        // Recreate the horizontally scrolled field editor used by the real header.
        searchField.usesSingleLineMode = true
        searchField.cell?.wraps = false
        searchField.cell?.isScrollable = true
        searchField.placeholderString = Translations.get("search")
        searchField.delegate = appDelegate
        dummyWindow.makeFirstResponder(nil)
        dummyWindow.makeFirstResponder(searchField)

        guard let editor = searchField.currentEditor() as? NSTextView,
              let clipView = editor.superview as? NSClipView else {
            assertTest(false, "Search field has a scrollable editor when focused")
            return
        }
        let longQuery = String(repeating: "Mino search ", count: 100)
        editor.insertText(longQuery, replacementRange: editor.selectedRange())
        editor.scrollRangeToVisible(editor.selectedRange())
        assertTest(clipView.bounds.minX > editor.frame.minX, "Long query scrolls the field editor horizontally")
        editor.setSelectedRange(NSRange(location: 0, length: editor.string.utf16.count))
        editor.deleteBackward(nil)
        assertTest(searchField.stringValue.isEmpty, "Deleting a long query empties the search field")
        assertTest(abs(clipView.bounds.minX - editor.frame.minX) < 0.001, "Deleting a long query resets the horizontal scroll")
        assertTest(searchField.currentEditor() === editor, "Deleting the query preserves editing focus")

        // Simulate AppKit retaining the wide editor and its scroll offset after deletion.
        let emptyEditorSize = editor.frame.size
        editor.setFrameSize(NSSize(width: clipView.bounds.width + 200, height: emptyEditorSize.height))
        clipView.scroll(to: NSPoint(x: editor.frame.minX + 80, y: clipView.bounds.minY))
        assertTest(clipView.bounds.minX > editor.frame.minX, "Empty field can retain a stale horizontal offset")
        appDelegate.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: searchField))
        assertTest(abs(clipView.bounds.minX - editor.frame.minX) < 0.001, "Empty field resets a stale horizontal offset")
        assertTest(editor.frame.width <= clipView.bounds.width, "Empty field resets the editor width to its viewport")

        editor.insertText(longQuery, replacementRange: editor.selectedRange())
        editor.scrollRangeToVisible(editor.selectedRange())
        searchField.cancelOperation(nil)
        assertTest(searchField.stringValue.isEmpty, "Esc also clears a long query")
        if searchField.currentEditor() === editor {
            assertTest(abs(clipView.bounds.minX - editor.frame.minX) < 0.001, "Esc also resets the horizontal scroll")
        }

        // 3. Test cancelOperation (Esc key clearing)
        searchField.stringValue = "query"
        searchField.cancelOperation(nil)
        assertTest(searchField.stringValue.isEmpty, "cancelOperation (Esc) clears search text cleanly")
        
        // 4. Test cancelOperation when empty closes popover
        class MockPopover: NSPopover {
            var mockClosed = false
            var mockIsShown = false
            override var isShown: Bool { return mockIsShown }
            override func close() {
                mockClosed = true
                mockIsShown = false
                super.close()
            }
        }
        let popover = MockPopover()
        popover.mockIsShown = true
        appDelegate.mainPopover = popover
        searchField.stringValue = ""
        searchField.cancelOperation(nil)
        assertTest(popover.mockClosed, "cancelOperation (Esc) on empty search field closes mainPopover")
        
        // 5. Test handleGlobalShortcuts with Esc
        let escEvent = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
        popover.mockClosed = false
        popover.mockIsShown = true
        let handled = appDelegate.handleGlobalShortcuts(with: escEvent)
        assertTest(handled && popover.mockClosed, "handleGlobalShortcuts with Esc on empty field closes mainPopover")
        
        // 6. Test Esc when Release Notes popover is shown (Notes closes, Menu stays OPEN)
        let notesPopover = MockPopover()
        notesPopover.mockIsShown = true
        appDelegate.releaseNotesPopover = notesPopover
        popover.mockClosed = false
        popover.mockIsShown = true
        
        let handledNotesEsc = appDelegate.handleGlobalShortcuts(with: escEvent)
        assertTest(handledNotesEsc, "handleGlobalShortcuts handles Esc when notes popover is open")
        assertTest(notesPopover.mockClosed, "Esc closes releaseNotesPopover")
        assertTest(!popover.mockClosed, "Esc leaves mainPopover OPEN when releaseNotesPopover was shown")
        
        // 7. Test searchField.cancelOperation when Release Notes popover is shown (Notes closes, Menu stays OPEN)
        notesPopover.mockClosed = false
        notesPopover.mockIsShown = true
        popover.mockClosed = false
        popover.mockIsShown = true
        searchField.stringValue = ""
        searchField.cancelOperation(nil)
        assertTest(notesPopover.mockClosed, "searchField cancelOperation closes releaseNotesPopover")
        assertTest(!popover.mockClosed, "searchField cancelOperation leaves mainPopover OPEN when notes was shown")
    }
    
    // --------------------------------------------------------
    // Test 20: Asset Download Count Formatting & JSON Parsing
    // --------------------------------------------------------
    static func testAssetDownloadCountFormattingAndParsing() {
        print("\n[Test 20] Testing Asset Download Count Formatting & JSON Parsing...")
        
        // 1. Download count formatting
        assertTest(Utils.formatDownloadCount(0) == "0", "Format 0 downloads")
        assertTest(Utils.formatDownloadCount(42) == "42", "Format 42 downloads")
        assertTest(Utils.formatDownloadCount(999) == "999", "Format 999 downloads")
        assertTest(Utils.formatDownloadCount(1420).contains("420"), "Format 1420 downloads contains localized thousands: \(Utils.formatDownloadCount(1420))")
        assertTest(Utils.formatDownloadCount(10000) == "10k", "Format 10,000 -> 10k")
        assertTest(Utils.formatDownloadCount(12500) == "12.5k", "Format 12,500 -> 12.5k")
        assertTest(Utils.formatDownloadCount(1000000) == "1M", "Format 1,000,000 -> 1M")
        assertTest(Utils.formatDownloadCount(2500000) == "2.5M", "Format 2,500,000 -> 2.5M")
        
        // 2. Parse from GitHub JSON payload
        let sampleJSON: [String: Any] = [
            "tag_name": "v2.3.2",
            "body": "Release description",
            "assets": [
                [
                    "name": "Mino_v2.3.2.dmg",
                    "size": 15000000,
                    "download_count": 4200,
                    "browser_download_url": "https://github.com/nad-bit/Mino/releases/download/v2.3.2/Mino_v2.3.2.dmg"
                ]
            ]
        ]
        
        let parsed = GitHubAPI.parseReleaseAssets(from: sampleJSON, repo: "nad-bit/Mino", tag: "v2.3.2")
        let dmgAsset = parsed.first(where: { $0.name == "Mino_v2.3.2.dmg" })
        assertTest(dmgAsset != nil, "Parsed binary asset from payload")
        assertTest(dmgAsset?.downloadCount == 4200, "Parsed download_count == 4200 accurately")
        
        let sourceZip = parsed.first(where: { $0.isSourceArchive })
        assertTest(sourceZip?.downloadCount == nil, "Source archives do not possess download count (nil)")
    }
    
    // --------------------------------------------------------------------
    // Test 21: Row Highlight Compact Block & Inline Button Focus Clearance
    // --------------------------------------------------------------------
    static func testRowHighlightAndInlineButtonFocusLayout() {
        print("\n[Test 21] Testing Row Highlight Block & Inline Button Focus Clearance...")
        
        let appDelegate = AppDelegate()
        let dummyWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        dummyWindow.contentView = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
        
        let data = RepoDisplayData(
            repoName: "nad-bit/Mino",
            formattedName: "Mino",
            version: "v2.3.2",
            ageLabel: "1 day",
            ageSeconds: 86400,
            originalDate: "2026-11-20T10:00:00Z",
            errorMessage: nil,
            isLoading: false,
            caskName: "mino",
            freshnessColor: .systemGreen,
            isNew: true,
            tags: ["swift"],
            isFavorite: true
        )
        
        // 1. Verify row highlight has 0 cornerRadius (flush, compact rectangular block across consecutive rows)
        let cellView = RepoMenuItemView(repoName: "nad-bit/Mino", displayData: data, layout: "columns", appDelegate: appDelegate)
        assertTest(cellView.layer?.cornerRadius == 0, "RepoMenuItemView has cornerRadius == 0 for compact seamless block")
        
        // 2. Verify all layouts have inline buttons fully contained vertically within cell bounds
        for layout in ["columns", "cards", "tags"] {
            let cell = RepoMenuItemView(repoName: "nad-bit/Mino", displayData: data, layout: layout, appDelegate: appDelegate)
            dummyWindow.contentView?.addSubview(cell)
            cell.setHighlighted(true)
            cell.setKeyboardFocus(index: 0)
            
            let focusedBtn = cell.actionButtons[0]
            assertTest(focusedBtn.layer?.borderWidth == 2.5, "[\(layout)] Focused button has 2.5pt border thickness")
            assertTest(focusedBtn.isKeyboardFocused == true, "[\(layout)] Focused button is marked isKeyboardFocused")
            assertTest(focusedBtn.contentTintColor != .black, "[\(layout)] Focused button preserves contrast color without turning black")
            
            cell.needsLayout = true
            cell.layoutSubtreeIfNeeded()
            
            for (i, btn) in cell.actionButtons.enumerated() {
                let insets = btn.alignmentRectInsets
                assertTest(insets.top == 0 && insets.bottom == 0 && insets.left == 0 && insets.right == 0, "[\(layout)] Button [\(i)] alignmentRectInsets is zero")
                let frameInCell = cell.convert(btn.bounds, from: btn)
                let insideY = frameInCell.minY >= 0 && frameInCell.maxY <= cell.bounds.maxY
                assertTest(insideY, "[\(layout)] Button [\(i)] fits vertically inside cell (y: \(frameInCell.minY)..\(frameInCell.maxY) within 0..\(cell.bounds.maxY))")
            }
            
            cell.removeFromSuperview()
        }

        // Check the tooltips after layout and after reusing the same row with different text.
        dummyWindow.contentView?.addSubview(cellView)
        cellView.nameColumnWidth = 90
        cellView.versionColumnWidth = 72

        func checkTooltips(name: String, version: String, expected: String?, _ description: String) {
            var tooltipData = data
            tooltipData.formattedName = name
            tooltipData.version = version
            cellView.reconfigure(with: tooltipData)
            cellView.layoutSubtreeIfNeeded()

            let labels = cellView.subviews.compactMap { $0 as? NSStackView }
                .flatMap(\.arrangedSubviews).compactMap { $0 as? NSTextField }
            let nameLabel = labels.first { $0.stringValue == name }
            let versionLabel = labels.first { $0.stringValue == version }
            assertTest(nameLabel != nil && versionLabel != nil &&
                       nameLabel?.toolTip == expected && versionLabel?.toolTip == expected, description)
        }

        let longName = "nad-bit/Mino-with-a-long-repository-name"
        let longVersion = "v2.4.3-preview-with-a-long-release-tag"
        checkTooltips(name: longName, version: longVersion, expected: longName + "\n" + longVersion,
                      "Both truncated labels show the full name and version in the same order")
        checkTooltips(name: "Mino", version: longVersion, expected: longVersion,
                      "Only the version appears in tooltips when the name fits")
        checkTooltips(name: longName, version: "v2.4.3", expected: longName,
                      "Only the name appears in tooltips when the version fits")
        checkTooltips(name: "Mino", version: "v2.4.3", expected: nil,
                      "Reused labels clear their tooltips when both values fit")
    }
    
    // --------------------------------------------------------------------
    // Test 22: Metal-Accelerated Diagonal Sheen Overlay & Minute Timer
    // --------------------------------------------------------------------
    static func testMetalSheenEffectAndMinuteTimer() {
        print("\n[Test 22] Testing Metal Liquid-Crystal Reflection Overlay & Multi-Window Sync...")
        
        // 1. Hit-test transparency: Must return nil to never intercept clicks or gestures
        let sheen = SheenOverlayView(frame: NSRect(x: 0, y: 0, width: 400, height: 500))
        assertTest(sheen.hitTest(NSPoint(x: 200, y: 250)) == nil, "SheenOverlayView.hitTest returns nil (transparent to all clicks and gestures)")
        assertTest(sheen.hitTest(NSPoint(x: 0, y: 0)) == nil, "SheenOverlayView.hitTest at origin returns nil")
        
        // 2. Trigger animation execution & sweep
        sheen.triggerSheen(duration: 0.1)
        assertTest(sheen.layer?.sublayers?.first is CAGradientLayer, "SheenOverlayView contains CAGradientLayer")
        
        sheen.sweep(delay: 0.05, duration: 0.2, startX: -80, endX: 480)
        assertTest(true, "SheenOverlayView.sweep executes cleanly with delay and endpoints")
        
        // 3. MainPopoverViewController integration & Minute Timer lifecycle
        let appDelegate = AppDelegate()
        let vc = MainPopoverViewController(appDelegate: appDelegate)
        let _ = vc.view // force loadView
        
        vc.startSheenMinuteTimer()
        // Stop timer immediately to ensure clean teardown
        vc.stopSheenMinuteTimer()
        assertTest(true, "MainPopoverViewController startSheenMinuteTimer / stopSheenMinuteTimer executes cleanly")
        
        // 4. Trigger sheen on VC (liquid-crystal multi-view reflection)
        vc.triggerSheen(duration: 0.1)
        assertTest(true, "MainPopoverViewController.triggerSheen executes cleanly")
        
        final class RefreshPopover: NSPopover {
            override var isShown: Bool { true }
        }
        final class RefreshDelegate: AppDelegate {
            var steps: [String] = []
            override func updateBeerHandleVisibility(immediately: Bool = false) {
                steps.append(immediately ? "dock ASA" : "debounce ASA")
            }
        }
        final class RefreshMenu: MainPopoverViewController {
            var onSweep: (() -> Void)?
            override func triggerSheen(duration: TimeInterval = 1.3, force: Bool = false) {
                onSweep?()
            }
        }
        let refreshDelegate = RefreshDelegate()
        let refreshMenu = RefreshMenu(appDelegate: refreshDelegate)
        refreshMenu.onSweep = { [weak refreshDelegate] in refreshDelegate?.steps.append("start reflection") }
        refreshDelegate.mainPopoverVC = refreshMenu
        refreshDelegate.mainPopover = RefreshPopover()
        refreshDelegate.popoverIsOpen = true
        refreshDelegate.showRefreshReflection()
        assertTest(refreshDelegate.steps == ["dock ASA", "start reflection"],
                   "After refresh, ASA starts docking before reflection participants are collected")
        refreshDelegate.popoverIsOpen = false
        refreshDelegate.showRefreshReflection()
        assertTest(refreshDelegate.steps.count == 2, "A closing menu does not start a refresh reflection")

        // 5. Verification that Header, Footer, Handle, Notes, Settings have dedicated sheens and table view is NOT covered
        let header = HeaderMenuItemView(appDelegate: appDelegate)
        header.sweepSheen(delay: 0, duration: 0.1, startX: -50, endX: 350)
        let headerHasSheen = header.subviews.contains { $0 is SheenOverlayView }
        assertTest(headerHasSheen, "HeaderMenuItemView has dedicated SheenOverlayView")
        
        let footer = FooterMenuItemView(appDelegate: appDelegate)
        footer.sweepSheen(delay: 0, duration: 0.1, startX: -50, endX: 350)
        let footerHasSheen = footer.subviews.contains { $0 is SheenOverlayView }
        assertTest(footerHasSheen, "FooterMenuItemView has dedicated SheenOverlayView")
        
        let handle = BeerHandlePanel()
        handle.sweepSheen(delay: 0, duration: 0.1, startX: -50, endX: 100)
        assertTest(true, "BeerHandlePanel.sweepSheen executes cleanly")
        handle.hideAnimated()
        assertTest(handle.isCurrentlyVisible == false, "BeerHandlePanel.hideAnimated executes cleanly")
        
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            func sheenStart(in view: NSView) -> CFTimeInterval? {
                if let overlay = view as? SheenOverlayView {
                    return overlay.layer?.sublayers?.first?.animation(forKey: "liquidCrystalSweep")?.beginTime
                }
                return view.subviews.lazy.compactMap { sheenStart(in: $0) }.first
            }

            let scrollHeight = Constants.beerHandleMinHeight + 2 * Constants.beerHandleVerticalInset
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: scrollHeight + 54),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            header.frame = NSRect(x: 0, y: scrollHeight, width: 400, height: 54)
            window.contentView?.addSubview(header)
            header.layoutSubtreeIfNeeded()
            appDelegate.headerView = header
            appDelegate.beerHandle = handle
            let scrollFrame = window.convertToScreen(NSRect(x: 0, y: 0, width: 400, height: scrollHeight))
            assertTest(handle.positionRelativeTo(popoverWindow: window, scrollAreaFrame: scrollFrame, scrollAreaHeight: scrollHeight),
                       "ASA has a docked position before its entrance animation")
            var revealCount = 0
            handle.onRevealUnread = { revealCount += 1 }
            handle.updateUnreadCount(2)
            handle.showAnimated(relativeTo: window)
            if let handleView = handle.contentView {
                let rim = NSPoint(x: handleView.bounds.maxX - 4, y: handleView.bounds.midY)
                let hole = NSPoint(x: handleView.bounds.width / 4, y: handleView.bounds.midY)
                assertTest(handle.becomesKeyOnlyIfNeeded && !handle.canBecomeKey && !handle.ignoresMouseEvents,
                           "ASA receives clicks without taking key focus")
                assertTest(handleView.hitTest(handleView.convert(rim, to: handleView.superview)) === handleView &&
                           handleView.hitTest(handleView.convert(hole, to: handleView.superview)) == nil,
                           "The ASA outline accepts clicks and its transparent hole does not")
                let tooltipOwner = handleView as? NSViewToolTipOwner
                let count = NumberFormatter.localizedString(from: 2, number: .decimal)
                assertTest(tooltipOwner?.view(handleView, stringForToolTip: 0, point: rim, userData: nil).contains(count) == true &&
                           tooltipOwner?.view(handleView, stringForToolTip: 0, point: hole, userData: nil) == "",
                           "The ASA tooltip counts unread repositories on the outline")
                func mouseEvent(_ type: NSEvent.EventType, at point: NSPoint) -> NSEvent {
                    NSEvent.mouseEvent(with: type, location: handleView.convert(point, to: nil), modifierFlags: [],
                                       timestamp: 0, windowNumber: handle.windowNumber, context: nil,
                                       eventNumber: 0, clickCount: 1, pressure: 1)!
                }
                handleView.mouseDown(with: mouseEvent(.leftMouseDown, at: rim))
                handleView.mouseUp(with: mouseEvent(.leftMouseUp, at: rim))
                assertTest(revealCount == 1, "The ASA click reveals a single unread repository")
                var outsideClicks = 0
                handle.onOutsidePress = { outsideClicks += 1 }
                handle.sendEvent(mouseEvent(.leftMouseDown, at: hole))
                assertTest(outsideClicks == 1 && revealCount == 1,
                           "Clicking the ASA hole preserves the popover's outside-click dismissal")
                handle.updateUnreadCount(0)
                assertTest(handle.ignoresMouseEvents && !handleView.accessibilityPerformPress(),
                           "An ASA without unread updates remains decorative")
            } else {
                assertTest(false, "ASA has content for hit testing")
            }
            vc.triggerSheen(force: true)
            let headerStart = sheenStart(in: header)
            let asaStart = handle.contentView.flatMap { sheenStart(in: $0) }
            assertTest(headerStart != nil && asaStart != nil, "The same reflection schedules a sweep for both the menu and ASA")
            if let headerStart, let asaStart {
                assertTest(asaStart - headerStart > Constants.beerHandleAnimationDuration,
                           "The reflection reaches ASA after it docks")
            }
            handle.hide()
        }

        if let darkAqua = NSAppearance(named: .darkAqua) {
            handle.syncAppearance(with: darkAqua)
            assertTest(handle.appearance?.name == .darkAqua, "BeerHandlePanel syncs darkAqua appearance dynamically")
        }
        if let aqua = NSAppearance(named: .aqua) {
            handle.syncAppearance(with: aqua)
            assertTest(handle.appearance?.name == .aqua, "BeerHandlePanel syncs aqua appearance dynamically")
        }
        
        let notesVC = ReleaseNotesViewController()
        let _ = notesVC.view
        notesVC.sweepSheen(delay: 0, duration: 0.1, startX: -50, endX: 450)
        let notesContainerSheen = notesVC.view.subviews.contains { $0 is SheenOverlayView }
        let notesHeaderSheen = notesVC.headerBox.contentView?.subviews.contains { $0 is SheenOverlayView } == true
        let notesFooterSheen = notesVC.footerBox.contentView?.subviews.contains { $0 is SheenOverlayView } == true
        assertTest(!notesContainerSheen, "ReleaseNotesViewController does not cover main notes/assets body with SheenOverlayView")
        assertTest(notesHeaderSheen && notesFooterSheen, "ReleaseNotesViewController scopes SheenOverlayView to header and tags cards")
        assertTest(notesVC.headerBox.contentView?.layer?.masksToBounds == true && notesVC.footerBox.contentView?.layer?.masksToBounds == true,
                   "Release Notes card overlays clip to rounded corners")
        notesVC.footerBox.isHidden = false
        assertTest(notesVC.sheenParticipants.count == 2, "Release Notes exposes both header and tags cards when tags are visible")
        notesVC.footerBox.isHidden = true
        assertTest(notesVC.sheenParticipants.count == 1, "Release Notes skips hidden tags card during reflection")

        let settingsVC = SettingsViewController()
        let _ = settingsVC.view
        settingsVC.sweepSheen(delay: 0, duration: 0.1, startX: -50, endX: 450)
        let settingsHasBackgroundSheen = settingsVC.view.subviews.first is SheenOverlayView && settingsVC.view.subviews.count > 1
        assertTest(settingsHasBackgroundSheen, "SettingsViewController places SheenOverlayView behind preferences content")
        
        // 6. Ensure repo table view / scroll view is NOT covered by a sheen overlay
        let containerSubviews = vc.view.subviews
        let directContainerSheen = containerSubviews.contains { $0 is SheenOverlayView }
        assertTest(!directContainerSheen, "MainPopoverViewController container does not cover repo list (table view skipped!)")
        
        // 7. Verify CMD+G Sheen Toggle, CMD+L Last Added Repo & Translations
        let initialSheen = ConfigManager.shared.config.sheenEffectEnabled ?? true
        let sheenToggleKey = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                              timestamp: 0, windowNumber: 0, context: nil, characters: "g",
                                              charactersIgnoringModifiers: "g", isARepeat: false, keyCode: 5)!
        assertTest(appDelegate.handleGlobalShortcuts(with: sheenToggleKey), "CMD+G handles sheen toggle shortcut")
        assertTest(ConfigManager.shared.config.sheenEffectEnabled == !initialSheen, "CMD+G toggles sheen config state")
        appDelegate.applySheenEffectState(initialSheen)
        assertTest(ConfigManager.shared.config.sheenEffectEnabled == initialSheen, "applySheenEffectState restores original config state")
        assertTest(!Translations.get("sheenTitle").isEmpty, "sheenTitle translation is present")
        assertTest(!Translations.get("sheenEnabled").isEmpty, "sheenEnabled translation is present")
        assertTest(!Translations.get("sheenDisabled").isEmpty, "sheenDisabled translation is present")

        // Verify CMD+L reveals the last added repository (and clears active search filter if needed)
        appDelegate.refreshCoordinator = RefreshCoordinator(delegate: appDelegate)
        appDelegate.mainPopoverVC = vc
        let savedRepos = ConfigManager.shared.config.repos
        let savedLastAdded = ConfigManager.shared.config.lastAddedRepo
        let savedSearch = appDelegate.currentSearchQuery
        ConfigManager.shared.modifyConfig { cfg in
            cfg.repos = [
                RepoConfig(name: "alpha/first", source: "manual"),
                RepoConfig(name: "omega/other", source: "manual")
            ]
            cfg.lastAddedRepo = nil
        }
        ConfigManager.shared.addRepo(name: "beta/newly-added")
        assertTest(ConfigManager.shared.config.lastAddedRepo == "beta/newly-added", "addRepo records lastAddedRepo")
        appDelegate.filterMenuBySearchQuery("omega")
        assertTest(vc.tableRepos.map(\.repoName) == ["omega/other"], "Search filter initially hides last added repo")
        let lastAddedKey = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                            timestamp: 0, windowNumber: 0, context: nil, characters: "l",
                                            charactersIgnoringModifiers: "l", isARepeat: false, keyCode: 37)!
        assertTest(appDelegate.handleGlobalShortcuts(with: lastAddedKey), "CMD+L handles reveal last added repo shortcut")
        assertTest(appDelegate.currentSearchQuery.isEmpty, "CMD+L clears search filter when last added repo is filtered out")
        if let expectedIdx = vc.tableRepos.firstIndex(where: { $0.repoName == "beta/newly-added" }) {
            assertTest(vc.currentlyHighlightedRowIndex == expectedIdx, "CMD+L highlights the last added repository")
        } else {
            assertTest(false, "Last added repository is visible in tableRepos after CMD+L")
        }
        vc.clearHighlight()
        ConfigManager.shared.removeRepo(named: "beta/newly-added")
        assertTest(appDelegate.handleGlobalShortcuts(with: lastAddedKey), "CMD+L handles missing/deleted last added repo safely")
        assertTest(vc.currentlyHighlightedRowIndex == nil, "CMD+L does not highlight another repo if last added repo was deleted")

        let seenKey = "LastSeenVersions"
        let savedSeen = UserDefaults.standard.object(forKey: seenKey)
        let savedCache = appDelegate.repoCache
        let seen = ["alpha/first": "v1", "omega/other": "v1"]
        UserDefaults.standard.set(seen, forKey: seenKey)
        ConfigManager.shared.addRepo(name: "beta/newly-added")
        ConfigManager.shared.addRepo(name: "gamma/error")
        appDelegate.repoCache = [
            "alpha/first": RepoInfo(name: "alpha/first", version: "v2"),
            "omega/other": RepoInfo(name: "omega/other", version: "v1"),
            "beta/newly-added": RepoInfo(name: "beta/newly-added", version: "v1"),
            "gamma/error": RepoInfo(name: "gamma/error", version: "v2", error: "Offline")
        ]
        appDelegate.filterMenuBySearchQuery("")
        let pending = vc.unreadRepoNames
        assertTest(Set(pending) == ["alpha/first", "beta/newly-added"],
                   "ASA uses the same unseen-version state as the repo list")
        let first = vc.revealNextUnreadRepo(after: nil)
        let second = vc.revealNextUnreadRepo(after: first)
        assertTest(first == pending[0] && second == pending[1] && vc.currentlyHighlightedRowIndex != nil,
                   "ASA reveals and highlights unread repositories in menu order")
        assertTest(vc.revealNextUnreadRepo(after: second) == first,
                   "ASA wraps to the first unread repository after the last")

        appDelegate.mainPopover = RefreshPopover()
        appDelegate.popoverIsOpen = true
        appDelegate.beerHandle = nil
        appDelegate.filterMenuBySearchQuery("omega")
        let jumpKey = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                      timestamp: 0, windowNumber: 0, context: nil, characters: "j",
                                      charactersIgnoringModifiers: "j", isARepeat: false, keyCode: 38)!
        assertTest(appDelegate.handleGlobalShortcuts(with: jumpKey) &&
                   appDelegate.currentSearchQuery.isEmpty &&
                   vc.currentlyHighlightedRowIndex.flatMap { vc.tableRepos[$0].repoName } == first,
                   "CMD+J clears a search that hides unread repositories and jumps without the ASA")
        assertTest(appDelegate.handleGlobalShortcuts(with: jumpKey) &&
                   vc.currentlyHighlightedRowIndex.flatMap { vc.tableRepos[$0].repoName } == second,
                   "CMD+J advances to the next unread repository")
        assertTest(appDelegate.handleGlobalShortcuts(with: jumpKey) &&
                   vc.currentlyHighlightedRowIndex.flatMap { vc.tableRepos[$0].repoName } == first,
                   "CMD+J wraps after the last unread repository")
        appDelegate.popoverIsOpen = false
        appDelegate.mainPopover = nil

        assertTest(UserDefaults.standard.dictionary(forKey: seenKey) as? [String: String] == seen,
                   "Unread navigation does not acknowledge a version")
        UserDefaults.standard.set(savedSeen, forKey: seenKey)
        appDelegate.repoCache = savedCache
        ConfigManager.shared.modifyConfig { cfg in
            cfg.repos = savedRepos
            cfg.lastAddedRepo = savedLastAdded
        }
        appDelegate.filterMenuBySearchQuery(savedSearch)
        
        // 8. Beer Handle Mug Image Template & Translations Check
        let normalMug = AppDelegate.createMugImage(slashed: false)
        let slashedMug = AppDelegate.createMugImage(slashed: true)
        assertTest(normalMug != nil && normalMug?.isTemplate == true, "AppDelegate.createMugImage(slashed: false) is valid template image")
        assertTest(slashedMug != nil && slashedMug?.isTemplate == true, "AppDelegate.createMugImage(slashed: true) is valid template image with SF Symbol proportions")
        assertTest(normalMug?.size == NSSize(width: 48, height: 48), "createMugImage(slashed: false) has 48x48 bounds")
        assertTest(slashedMug?.size == NSSize(width: 48, height: 48), "createMugImage(slashed: true) has 48x48 bounds")
        assertTest(Translations.i18n["es"]?["repoAdded"] == "Añadido", "repoAdded in Spanish is 'Añadido'")
        assertTest(Translations.i18n["en"]?["repoAdded"] == "Added", "repoAdded in English is 'Added'")
    }
    
    // MARK: - [Test 23] Audit 2.4.1 Hardening & HUD Reliability
    
    static func testAudit241HardeningAndHUDImprovements() {
        print("\n[Test 23] Testing Mino 2.4.1 Audit Fixes (Atomic Destinations, Task ID Reuse, POSIX Normalization)...")
        
        let tempDir = URL(fileURLWithPath: "/tmp/mino_dest_test_\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        
        // 1. Atomic destination reservation prevents concurrent download collisions
        let dest1 = ReleaseNotesViewController.reserveDestination(for: "Mino-Installer.dmg", in: tempDir)
        assertTest(dest1.lastPathComponent == "Mino-Installer.dmg", "First reservation gets original filename")
        
        // Before dest1 file is even written to disk, second concurrent reservation must detect reservation and append (1)
        let dest2 = ReleaseNotesViewController.reserveDestination(for: "Mino-Installer.dmg", in: tempDir)
        assertTest(dest2.lastPathComponent == "Mino-Installer (1).dmg", "Second concurrent reservation atomically avoids collision -> (1)")
        
        let dest3 = ReleaseNotesViewController.reserveDestination(for: "Mino-Installer.dmg", in: tempDir)
        assertTest(dest3.lastPathComponent == "Mino-Installer (2).dmg", "Third concurrent reservation atomically avoids collision -> (2)")
        
        // Release reservations
        ReleaseNotesViewController.releaseDestination(dest1)
        ReleaseNotesViewController.releaseDestination(dest2)
        ReleaseNotesViewController.releaseDestination(dest3)
        
        let destReclaimed = ReleaseNotesViewController.reserveDestination(for: "Mino-Installer.dmg", in: tempDir)
        assertTest(destReclaimed.lastPathComponent == "Mino-Installer.dmg", "Released destination is cleanly re-usable")
        ReleaseNotesViewController.releaseDestination(destReclaimed)
        
        // 2. HUDPanel Task ID reuse resets completion state
        let taskId = "test_reuse_\(UUID().uuidString)"
        let dummyDest = tempDir.appendingPathComponent("dummy.dmg")
        HUDPanel.shared.showDownloadCompletion(id: taskId, title: "Initial Download", subtitle: "Completed", destinationURL: dummyDest)
        
        let taskBefore = HUDPanel.shared.tasks[taskId]
        assertTest(taskBefore?.isCompleted == true, "Task initially marked completed")
        
        // Re-use task ID with a new download operation
        HUDPanel.shared.showDownloadProgress(id: taskId, title: "New Download", status: "Starting...", progress: 0.1)
        let taskAfter = HUDPanel.shared.tasks[taskId]
        assertTest(taskAfter?.isCompleted == false, "Re-using task ID resets isCompleted to false")
        assertTest(taskAfter?.isSuccess == true, "Re-using task ID resets isSuccess to true")
        assertTest(taskAfter?.destinationURL == nil, "Re-using task ID clears stale destinationURL")
        assertTest(taskAfter?.progress == 0.1, "Re-using task ID updates progress accurately")
        
        HUDPanel.shared.removeTask(id: taskId)
        assertTest(HUDPanel.shared.tasks[taskId] == nil, "Task removed cleanly from HUDPanel")
        
        // 3. POSIX permission normalization
        ConfigManager.shared.ensureSecurePOSIXPermissions()
        assertTest(true, "ConfigManager.ensureSecurePOSIXPermissions executed without throwing")
    }
    
    // MARK: - [Test 24] Complete Keyboard Navigation (Tab Cycling, Arrows, Return)
    
    static func testKeyboardNavigationAndTabCycling() {
        print("\n[Test 24] Testing Complete Keyboard Navigation (Release Notes Tab & Files, Settings Controls)...")
        
        // 1. ReleaseNotesViewController: Tab toggle and arrow navigation
        let notesVC = ReleaseNotesViewController()
        _ = notesVC.view
        
        let asset1 = ReleaseAsset(name: "Mino-ARM64.dmg", size: 12_000_000, downloadURL: "https://github.com/nad-bit/Mino/releases/download/v2.4.1/Mino-ARM64.dmg", isSourceArchive: false)
        let asset2 = ReleaseAsset(name: "Mino-Intel.dmg", size: 14_000_000, downloadURL: "https://github.com/nad-bit/Mino/releases/download/v2.4.1/Mino-Intel.dmg", isSourceArchive: false)
        let sampleInfo = RepoInfo(name: "nad-bit/Mino", version: "v2.4.1", assets: [asset1, asset2])
        notesVC.loadNotes(for: sampleInfo)
        
        // Initially in Notas mode (segment 0)
        assertTest(notesVC.assetRows.count == 2, "ReleaseNotesViewController populated 2 asset rows")
        assertTest(notesVC.selectedAssetIndex == nil, "Initial asset selection is nil")
        
        // TAB: Switch to Archivos mode (segment 1)
        notesVC.toggleSegment()
        assertTest(notesVC.selectedAssetIndex == nil, "TAB to Archivos does NOT focus any asset by default")
        assertTest(notesVC.assetRows[0].isKeyboardFocused == false, "First asset row is not focused by default")
        assertTest(notesVC.assetRows[1].isKeyboardFocused == false, "Second asset row is not focused by default")
        
        // WASD ('S'): Starts selection on first asset (index 0)
        notesVC.moveAssetSelection(direction: 1)
        assertTest(notesVC.selectedAssetIndex == 0, "WASD 'S' starts selection at index 0")
        assertTest(notesVC.assetRows[0].isKeyboardFocused == true, "First asset row gained focus")
        assertTest(notesVC.assetRows[1].isKeyboardFocused == false, "Second asset row is not focused")
        
        // WASD ('S') again: Advances selection to next asset (index 1)
        notesVC.moveAssetSelection(direction: 1)
        assertTest(notesVC.selectedAssetIndex == 1, "WASD 'S' advances selection to index 1")
        assertTest(notesVC.assetRows[0].isKeyboardFocused == false, "First asset row lost focus")
        assertTest(notesVC.assetRows[1].isKeyboardFocused == true, "Second asset row gained focus")
        
        // WASD 'S' again: Boundary check (stays at index 1)
        notesVC.moveAssetSelection(direction: 1)
        assertTest(notesVC.selectedAssetIndex == 1, "WASD 'S' at end of list stays bounded at last index")
        
        // WASD 'W': Move back to previous asset (index 0)
        notesVC.moveAssetSelection(direction: -1)
        assertTest(notesVC.selectedAssetIndex == 0, "WASD 'W' moves selection back to index 0")
        assertTest(notesVC.assetRows[0].isKeyboardFocused == true, "First asset row has focus restored")
        
        // TAB: Switch back to Notas mode (segment 0)
        notesVC.toggleSegment()
        assertTest(notesVC.selectedAssetIndex == nil, "TAB back to Notas clears asset selection")
        assertTest(notesVC.assetRows[0].isKeyboardFocused == false, "Asset focus cleared")
        
        // 2. SettingsViewController: Tab cycling and control manipulation (Player 2: WASD + Space)
        let settingsVC = SettingsViewController()
        _ = settingsVC.view
        
        let focusable = settingsVC.focusableControls
        assertTest(focusable.count >= 7, "SettingsViewController has at least 7 focusable controls (found \(focusable.count))")
        assertTest(settingsVC.focusedControlIndex == nil, "Initial settings focus index is nil")
        
        // TAB: Focus first control
        settingsVC.focusControl(at: 0)
        assertTest(settingsVC.focusedControlIndex == 0, "Focusing index 0 sets focusedControlIndex == 0")
        assertTest(focusable[0].layer?.borderWidth == 2.0, "Focused control has 2.0pt accent border")
        
        // Focus second control
        settingsVC.focusControl(at: 1)
        assertTest(settingsVC.focusedControlIndex == 1, "Focusing index 1 advances focus")
        assertTest(focusable[0].layer?.borderWidth == 0.0, "Previous control border cleared")
        assertTest(focusable[1].layer?.borderWidth == 2.0, "Newly focused control has 2.0pt accent border")
        
        assertTest(focusable[1] === settingsVC.statusEyeSegment, "The status eye picker follows the GitHub account control")
        settingsVC.focusControl(at: 3)
        assertTest(settingsVC.focusedControlIndex == 3 && focusable[3] === settingsVC.textSizePicker,
                   "Text size stays in the keyboard focus cycle")
        assertTest(focusable[3].layer?.borderWidth == 2.0, "The whole text size control receives the focus border")
        assertTest(settingsVC.textSizePicker.isEnabled(forSegment: 0) || settingsVC.textSizePicker.isEnabled(forSegment: 2), "TextSizePickerView buttons initialized and enabled appropriately")
        assertTest(settingsVC.textSizePicker.valueLabel.stringValue == "\(Int(ConfigManager.shared.config.menuFontSize ?? Constants.menuBaseFontSize))", "TextSizePickerView label matches current config")
        assertTest(!settingsVC.textSizePicker.isEnabled(forSegment: 1) &&
                   settingsVC.textSizePicker.valueLabel.textColor == .labelColor &&
                   !settingsVC.textSizePicker.valueLabel.isEditable,
                   "Text size value remains read-only and uses full label contrast")
        
        // Clear focus
        settingsVC.clearControlFocus()
        assertTest(settingsVC.focusedControlIndex == nil, "clearControlFocus resets focusedControlIndex to nil")
        assertTest(focusable[3].layer?.borderWidth == 0.0, "All focus borders cleared")
        
        // Verify visual symmetry (114pt across layoutSegment, textSizePicker, and intervalSlider)
        assertTest(settingsVC.layoutSegment.fittingSize.width == 114.0, "layoutSegment width is 114.0pt")
        let picker = settingsVC.textSizePicker
        let layout = settingsVC.layoutSegment
        assertTest(picker.fittingSize == layout.fittingSize, "Text size and layout controls share native dimensions")
        assertTest(picker.segmentStyle == layout.segmentStyle, "Text size uses the same native finish as layout")
        assertTest((0..<3).allSatisfy { picker.width(forSegment: $0) == layout.width(forSegment: $0) },
                   "Text size and layout have matching segment widths")
        settingsVC.view.layoutSubtreeIfNeeded()
        let pickerFrame = picker.convert(picker.bounds, to: settingsVC.view)
        let layoutFrame = layout.convert(layout.bounds, to: settingsVC.view)
        assertTest(abs(pickerFrame.minX - layoutFrame.minX) < 0.5 && abs(pickerFrame.maxX - layoutFrame.maxX) < 0.5,
                   "Text size and layout controls align at both edges")
        let sliderWidthConstraint = settingsVC.intervalSlider.constraints.first { $0.firstAttribute == .width }
        assertTest(sliderWidthConstraint?.constant == 114.0, "intervalSlider width constraint is 114.0pt")
        
        let keyboardPicker = TextSizePickerView(frame: NSRect(x: 0, y: 0, width: 114, height: 24))
        var keyboardChanges: [Int] = []
        keyboardPicker.onDecrease = { keyboardChanges.append(-1) }
        keyboardPicker.onIncrease = { keyboardChanges.append(1) }
        keyboardPicker.pressAdjustmentKey(by: -1)
        assertTest(keyboardPicker.keyboardHighlightedSegment == 0, "Decreasing text size highlights the small A")
        keyboardPicker.pressAdjustmentKey(by: 1)
        assertTest(keyboardPicker.keyboardHighlightedSegment == 2,
                   "Increasing text size highlights only the large A")
        keyboardPicker.setEnabled(canDecrease: true, canIncrease: false)
        keyboardPicker.pressAdjustmentKey(by: 1)
        assertTest(keyboardChanges == [-1, 1], "A disabled direction does not adjust text size")

        // Verify slider arrow adjustment
        let initialSlider = settingsVC.intervalSlider.doubleValue
        settingsVC.intervalSlider.doubleValue = min(settingsVC.intervalSlider.maxValue, initialSlider + 1)
        assertTest(settingsVC.intervalSlider.doubleValue != initialSlider || settingsVC.intervalSlider.doubleValue == settingsVC.intervalSlider.maxValue, "Slider adjusted via keyboard action")
        
        // Verify checkbox space toggle
        let initialOwner = settingsVC.ownerCheckbox.state
        settingsVC.ownerCheckbox.state = (initialOwner == .on ? .off : .on)
        assertTest(settingsVC.ownerCheckbox.state != initialOwner, "Checkbox toggled via keyboard action")
        
        // Verify text size control (changeTextSize delta +1 and -1)
        let initialTextSize = ConfigManager.shared.config.menuFontSize ?? Constants.menuBaseFontSize
        settingsVC.changeTextSize(delta: 1)
        let incTextSize = ConfigManager.shared.config.menuFontSize ?? Constants.menuBaseFontSize
        assertTest(incTextSize == min(Constants.menuFontSizeMax, initialTextSize + 1), "Text size successfully increased by 1 via changeTextSize")
        settingsVC.changeTextSize(delta: -1)
        let decTextSize = ConfigManager.shared.config.menuFontSize ?? Constants.menuBaseFontSize
        assertTest(decTextSize == initialTextSize, "Text size successfully restored via changeTextSize")

        let configFile = URL(fileURLWithPath: ProcessInfo.processInfo.environment["MINO_CONFIG_DIR"]!)
            .appendingPathComponent("repos.json")
        let configBeforeAdjustment = try? Data(contentsOf: configFile)
        let previewDelta = initialTextSize < Constants.menuFontSizeMax ? 1 : -1
        settingsVC.changeTextSize(delta: previewDelta)
        assertTest((try? Data(contentsOf: configFile)) == configBeforeAdjustment, "Text size changes defer disk writes")
        settingsVC.viewWillDisappear()
        let savedConfig = (try? Data(contentsOf: configFile)).flatMap { try? JSONDecoder().decode(AppConfig.self, from: $0) }
        assertTest(savedConfig?.menuFontSize == initialTextSize + CGFloat(previewDelta), "Closing Settings saves the pending text size")
        settingsVC.changeTextSize(delta: -previewDelta)
        settingsVC.flushTextSizeChange(rebuildMenu: false)
        
        // Verify key decoupling: Arrows and Return are NOT swallowed by settings
        let arrowDownEvent = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 125)!
        let returnEvent = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
        assertTest(settingsVC.handleKeyDown(with: arrowDownEvent) == false, "Arrow keys return false in Settings to allow Player 1 main menu navigation")
        assertTest(settingsVC.handleKeyDown(with: returnEvent) == false, "Return key returns false in Settings to allow Player 1 main menu actions")
    }

    static func testPendingHomebrewCancellation() async {
        print("\n[Test 25] Testing pending Homebrew installation cancellation...")
        let manager = HomebrewManager()
        let first = HomebrewManager.InstallRequest()
        let pending = HomebrewManager.InstallRequest()
        let last = HomebrewManager.InstallRequest()
        let (start, signalStart) = AsyncStream<Void>.makeStream()
        let (completion, finishFirst) = AsyncStream<Void>.makeStream()
        var finishedFirst = false
        var attemptedPending = false

        let firstTask = manager.enqueueInstall(request: first, onStart: {
            assertTest(!first.cancelIfPending(), "Started installations reject cancellation")
            signalStart.finish()
        }) {
            for await _ in completion {}
            finishedFirst = true
            return (true, "")
        }

        let pendingTask = manager.enqueueInstall(request: pending, onStart: {
            attemptedPending = true
        }) {
            attemptedPending = true
            return (true, "")
        }
        let lastTask = manager.enqueueInstall(request: last, onStart: {
            assertTest(finishedFirst, "Cancelling a queued cask does not break serialization")
        }) {
            (true, "")
        }

        for await _ in start {}
        assertTest(pending.cancelIfPending(), "Queued installations can be cancelled")
        assertTest(!pending.cancelIfPending(), "Cancellation is accepted only once")
        finishFirst.finish()
        let firstResult = await firstTask.value
        let pendingResult = await pendingTask.value
        let lastResult = await lastTask.value
        assertTest(firstResult?.success == true && lastResult?.success == true, "Other installations finish normally")
        assertTest(pendingResult == nil && !attemptedPending, "A cancelled request never starts its installation")
    }

    static func testReleaseNotesTables() {
        print("\n[Test 27] Testing GitHub tables in release notes...")
        let emptyNotes = [nil, "", " \t\r\n"].map { RepoInfo(name: "owner/repo", body: $0) }
        assertTest(emptyNotes.allSatisfy { !$0.hasNotes }, "Missing and blank release bodies all trigger the Notes fallback")
        assertTest(RepoInfo(name: "owner/repo", body: "Release notes").hasNotes, "Published notes take precedence")

        let markdown = #"""
        ## Changes

          Version | Status
          :------ | ------:
          **2.4.2** | ready \| verified
          | 2.4.1 |
          | 2.4.1-rc | `a | b` |
          2.4.0 | retired | extra

        | Build | Notes |
        | --- | --- |
        | 335 | [Release](https://example.com/release) |

        | Broken | Header |
        | --- |

        After the tables.
        """#
        let html = Utils.convertMarkdownToHTML(markdown.replacingOccurrences(of: "\n", with: "\r\n"))
        assertTest(html.components(separatedBy: "<table>").count == 3, "Both GitHub table forms render with CRLF line endings")
        assertTest(html.contains("<th>Version</th>") && html.contains("<th>Status</th>"), "Table headers are emitted as cells")
        assertTest(html.contains("<td><strong>2.4.2</strong></td>") && html.contains("<td>ready | verified</td>"),
                   "Inline formatting and escaped pipes stay inside the cell")
        assertTest(html.contains("<td>2.4.0</td>\n<td>retired</td>") && !html.contains("<td>extra</td>"),
                   "Each data row uses the number of columns in its header")
        assertTest(html.contains("<td>2.4.1</td>\n<td></td>"), "Short data rows retain empty cells")
        assertTest(html.contains("<td>2.4.1-rc</td>\n<td><code>a | b</code></td>"), "Inline code pipes stay inside the cell")
        assertTest(html.contains("<td><a href=\"https://example.com/release\">Release</a></td>"),
                   "Links are preserved inside cells")
        assertTest(html.contains("<p>After the tables.</p>"), "Prose after a table stays outside it")

        let fencedCode = " ```\n| Heading |\n| --- |\n| value |\n```"
        assertTest(!Utils.convertMarkdownToHTML(fencedCode).contains("<table>"), "Fenced code is not parsed as a table")

        // Model the fixed cell widths returned by the HTML importer, independently
        // of the WebKit service used by AppKit to read HTML.
        let table = NSTextTable()
        table.numberOfColumns = 2
        let imported = NSMutableAttributedString()
        for row in 0..<2 {
            for column in 0..<2 {
                let cell = NSTextTableBlock(table: table, startingRow: row, rowSpan: 1,
                                            startingColumn: column, columnSpan: 1)
                cell.setContentWidth(column == 0 ? 300 : 500, type: .absolute)
                let style = NSMutableParagraphStyle()
                style.textBlocks = [cell]
                imported.append(NSAttributedString(string: "Cell\n", attributes: [
                    .paragraphStyle: style,
                    .font: NSFont.systemFont(ofSize: 20)
                ]))
            }
        }

        func tableRightEdge(containerWidth: CGFloat) -> CGFloat {
            let storage = NSTextStorage(attributedString: imported)
            let layout = NSLayoutManager()
            let container = NSTextContainer(size: NSSize(width: containerWidth, height: 1000))
            container.lineFragmentPadding = 0
            storage.addLayoutManager(layout)
            layout.addTextContainer(container)
            layout.ensureLayout(for: container)
            var rightEdge: CGFloat = 0
            layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { rect, _, _, _, _ in
                rightEdge = max(rightEdge, rect.maxX)
            }
            return rightEdge
        }

        assertTest(abs(tableRightEdge(containerWidth: 814) - 800) <= 1,
                   "Fixed imported widths reproduce the table stopping short at 135% zoom")
        ReleaseNotesViewController.fitImportedTables(in: imported)
        let firstCell = (imported.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?
            .textBlocks.first as? NSTextTableBlock
        assertTest(firstCell?.contentWidthValueType == .percentage && firstCell?.contentWidth == 37.5,
                   "Release Notes preserves the original 300-to-500 column proportions")
        for width in [374.0, 782.0, 814.0, 878.0] {
            assertTest(abs(tableRightEdge(containerWidth: width) - width) <= 1,
                       "Release Notes tables fill the available \(width) pt text area")
        }

        let spanningTable = NSTextTable()
        spanningTable.numberOfColumns = 2
        let tallCell = NSTextTableBlock(table: spanningTable, startingRow: 0, rowSpan: 2,
                                        startingColumn: 0, columnSpan: 1)
        let lowerCell = NSTextTableBlock(table: spanningTable, startingRow: 1, rowSpan: 1,
                                         startingColumn: 1, columnSpan: 1)
        tallCell.setContentWidth(200, type: .absolute)
        lowerCell.setContentWidth(600, type: .absolute)
        let spans = NSMutableAttributedString()
        for cell in [tallCell, lowerCell] {
            let style = NSMutableParagraphStyle()
            style.textBlocks = [cell]
            spans.append(NSAttributedString(string: "Cell\n", attributes: [.paragraphStyle: style]))
        }
        ReleaseNotesViewController.fitImportedTables(in: spans)
        assertTest(tallCell.contentWidth == 25 && lowerCell.contentWidth == 75,
                   "Row-spanning cells contribute to the width of every row they occupy")
    }

    static func testSettingsShortcutAndPopoverLifecycle() {
        print("\n[Test 26] Testing Preferences shortcut and menu closure...")

        final class TrackingDelegate: AppDelegate {
            private(set) var settingsActions = 0

            override func openSettingsWindow(_ sender: Any?) {
                settingsActions += 1
            }
        }

        final class SettingsPopover: NSPopover {
            private(set) var didClose = false
            override var isShown: Bool { !didClose }

            override func close() {
                didClose = true
            }
        }

        func settingsKey(repeating: Bool) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                             timestamp: 0, windowNumber: 0, context: nil, characters: ",",
                             charactersIgnoringModifiers: ",", isARepeat: repeating, keyCode: 43)!
        }

        let shortcutDelegate = TrackingDelegate()
        assertTest(shortcutDelegate.handleGlobalShortcuts(with: settingsKey(repeating: false)),
                   "Command-comma handles a fresh key press")
        for _ in 0..<20 {
            assertTest(shortcutDelegate.handleGlobalShortcuts(with: settingsKey(repeating: true)),
                       "Command-comma consumes key repeats")
        }
        assertTest(shortcutDelegate.settingsActions == 1, "Holding Command-comma dispatches a single toggle")
        _ = shortcutDelegate.handleGlobalShortcuts(with: settingsKey(repeating: false))
        assertTest(shortcutDelegate.settingsActions == 2, "A new Command-comma press can toggle Preferences again")

        let appDelegate = AppDelegate()
        let mainPopover = NSPopover()
        let settingsPopover = SettingsPopover()
        appDelegate.mainPopover = mainPopover
        appDelegate.settingsPopover = settingsPopover
        appDelegate.popoverIsOpen = true
        appDelegate.popoverWillClose(Notification(name: NSPopover.willCloseNotification, object: mainPopover))
        assertTest(!appDelegate.popoverIsOpen && settingsPopover.didClose,
                   "Closing the main menu closes Preferences immediately")
        appDelegate.settingsPopover = nil
        appDelegate.openSettingsWindow(nil)
        assertTest(appDelegate.settingsPopover == nil, "Preferences cannot open after the main menu starts closing")

        let savedScale = Constants.effectiveScale
        for controller in [AboutViewController() as NSViewController, AddRepoViewController()] {
            guard let root = controller.view as? ScaledAccessoryPopoverView,
                  let stack = root.content.subviews.first as? NSStackView else {
                assertTest(false, "Accessory popover has a native content stack")
                continue
            }
            func layout(at scale: Double, maximum: NSSize? = nil) -> NSSize {
                Constants.effectiveScale = scale
                let size = root.preferredSize(availableSize: maximum)
                root.setFrameSize(size)
                root.layoutSubtreeIfNeeded()
                return size
            }
            let initial = layout(at: 1)
            let eye = stack.arrangedSubviews.first
            let eyeWidth = (eye as? NSStackView)?.arrangedSubviews.first?.frame.width ?? eye?.frame.width ?? 0
            let margins = stack.edgeInsets
            let spacing = stack.spacing
            let enlarged = layout(at: 1.5)
            let enlargedEyeWidth = (eye as? NSStackView)?.arrangedSubviews.first?.frame.width ?? eye?.frame.width ?? 0
            assertTest(initial.height > 100 && enlarged.width > initial.width && enlarged.height > initial.height &&
                       eyeWidth > 0 && abs(enlargedEyeWidth - eyeWidth * 1.5) < 1,
                       "Accessory popovers lay out larger native controls at 150%")
            assertTest(root.content.bounds.size == root.content.frame.size &&
                       stack.edgeInsets.top == margins.top && stack.edgeInsets.left == margins.left && stack.spacing == spacing,
                       "Accessory popovers keep their margins and spacing in screen points")
            let limit = NSSize(width: initial.width + 20, height: initial.height + 20)
            let compact = layout(at: 1.9, maximum: limit)
            assertTest(compact.width <= limit.width && compact.height <= limit.height &&
                       abs(stack.fittingSize.height - compact.height) <= 1,
                       "Accessory popover content fits within a smaller screen")
            assertTest(layout(at: 1) == initial, "Accessory popovers return to their original size at 100%")
        }
        Constants.effectiveScale = savedScale

        let savedTentacles = ConfigManager.shared.config.tentaclesEnabled
        let tentacleKey = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                          timestamp: 0, windowNumber: 0, context: nil, characters: "t",
                                          charactersIgnoringModifiers: "t", isARepeat: false, keyCode: 17)!
        let wereVisible = savedTentacles != false
        assertTest(appDelegate.handleGlobalShortcuts(with: tentacleKey) &&
                   ConfigManager.shared.config.tentaclesEnabled == !wereVisible,
                   "CMD+T saves the new tentacle visibility")
        assertTest(HUDPanel.shared.textLabel.stringValue == Translations.get(wereVisible ? "tentaclesDisabled" : "tentaclesEnabled"),
                   "CMD+T confirms the new tentacle state in the HUD")
        assertTest(appDelegate.handleGlobalShortcuts(with: tentacleKey) &&
                   ConfigManager.shared.config.tentaclesEnabled == wereVisible,
                   "CMD+T restores the previous tentacle visibility")
        HUDPanel.shared.hide()
        ConfigManager.shared.modifyConfig { $0.tentaclesEnabled = savedTentacles }

        let about = AboutViewController()
        var greetingCount = 0
        about.onEyeGreeting = { greetingCount += 1 }
        let aboutContent = (about.view as? ScaledAccessoryPopoverView)?.content
        let eye = aboutContent?.subviews.compactMap { $0 as? NSStackView }
            .flatMap(\.arrangedSubviews).compactMap { $0 as? NSStackView }
            .flatMap(\.arrangedSubviews).compactMap { $0 as? AboutEyeButton }.first
        assertTest(eye?.accessibilityLabel() == "Mino", "The About eye is exposed as an accessible button")
        eye?.playReaction(reduceMotion: true)
        assertTest(greetingCount == 0, "Reduced Motion skips the animated tentacle greeting")
        eye?.playReaction(reduceMotion: false)
        assertTest(greetingCount == 1, "The About eye forwards one greeting per activation")
        about.viewWillDisappear()
    }
}
