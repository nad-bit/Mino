import Cocoa
import CryptoKit

class Utils {
    private static let isoFormatter = ISO8601DateFormatter()
    
    static func parseDate(dateString: String?) -> Date? {
        guard let dateString = dateString else { return nil }
        return isoFormatter.date(from: dateString)
    }
    
    static func getReleaseAge(dateString: String?) -> (label: String, seconds: Double) {
        guard let releaseDate = parseDate(dateString: dateString) else {
            return ("N/A", .infinity)
        }
        
        let secondsDiff = Date().timeIntervalSince(releaseDate)
        
        if secondsDiff < 0 {
            return ("0 " + Translations.get("unitMin"), 0)
        }
        
        if secondsDiff < 3600 {
            let minutes = max(1, Int(round(secondsDiff / 60)))
            return ("\(minutes) " + Translations.get("unitMin"), secondsDiff)
        } else if secondsDiff < 86400 {
            let hours = max(1, Int(floor(secondsDiff / 3600)))
            let hoursLabel = hours == 1 ? Translations.get("unitHour") : Translations.get("unitHoursPlural")
            return ("\(hours) \(hoursLabel)", secondsDiff)
        } else {
            let daysFloat = secondsDiff / 86400
            let daysCount = max(1, Int(floor(daysFloat)))
            let daysLabel = daysCount == 1 ? Translations.get("unitDay") : Translations.get("days")
            return ("\(daysCount) \(daysLabel)", secondsDiff)
        }
    }
    
    private static let githubUrlRegex = try? NSRegularExpression(pattern: "github\\.com/([A-Za-z0-9][A-Za-z0-9_-]*/[A-Za-z0-9_.-]+)")
    private static let githubExactRegex = try? NSRegularExpression(pattern: "^([A-Za-z0-9][A-Za-z0-9_-]*/[A-Za-z0-9_.-]+)$")

    static func getGitHubRepoFromClipboard() -> String? {
        if let clipboard = NSPasteboard.general.string(forType: .string) {
            // Performance guard: Don't process massive clipboard contents
            if clipboard.count > 1000 { return nil }
                
            let text = clipboard.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { return nil }
            
            // 1. Support the new smart brew syntax
            if text.lowercased().hasPrefix("brew:") {
                return text // Return the whole thing including brew:
            }
            
            // 2. Try finding a full GitHub URL in the string
            if let match = githubUrlRegex?.firstMatch(in: text, options: [], range: NSRange(location: 0, length: text.utf16.count)),
               let r = Range(match.range(at: 1), in: text) {
                let candidate = stripGitSuffix(String(text[r]))
                if candidate.split(separator: "/").count == 2 {
                    return candidate
                }
            }
            
            // 3. Check if the ENTIRE string is "owner/repo" isolated.
            if let match = githubExactRegex?.firstMatch(in: text, options: [], range: NSRange(location: 0, length: text.utf16.count)),
               let r = Range(match.range(at: 1), in: text) {
                let candidate = stripGitSuffix(String(text[r]))
                if candidate.split(separator: "/").count == 2 {
                    return candidate
                }
            }
        }
        return nil
    }
    
    static let appIconColor: NSColor = AppPersonality.color
    
    private static let commentRegex = try? NSRegularExpression(pattern: "<!--[\\s\\S]*?-->")
    private static let orderedListRegex = try? NSRegularExpression(pattern: "^\\d+\\.\\s+(.*)")
    private static let linkRegex = try? NSRegularExpression(pattern: "\\[([^\\]]*?)\\]\\(([^\\)]*?)\\)")
    private static let bareUrlRegex = try? NSRegularExpression(pattern: "https?://[^\\s<>\"]+")
    private static let mentionRegex = try? NSRegularExpression(pattern: "(?<=^|[\\s(])@([a-zA-Z0-9](?:[a-zA-Z0-9]|-(?=[a-zA-Z0-9])){0,38})(?=[\\s.,;:!?)]|$)")
    private static let issueRefRegex = try? NSRegularExpression(pattern: "(?<=^|[\\s(,])#([0-9]+)(?=[\\s.,;:!?)]|$)")
    private static let boldRegex = try? NSRegularExpression(pattern: "\\*\\*(.*?)\\*\\*")
    private static let italicRegex = try? NSRegularExpression(pattern: "(?<!\\*)\\*(?!\\*)(.*?)(?<!\\*)\\*(?!\\*)")
    private static let inlineCodeRegex = try? NSRegularExpression(pattern: "`(.*?)`")
    private static let rawHtmlTagRegex = try? NSRegularExpression(pattern: "<[^>]+>")

    static let releaseNotesCSS = """
    <style>
      body { margin: 0; padding: 0; }
      h1, h2, h3, h4, h5, h6 { margin-top: 12px; margin-bottom: 3px; font-weight: bold; }
      ul, ol { margin-top: 2px; margin-bottom: 6px; padding-left: 18px; }
      li { margin-top: 1px; margin-bottom: 2px; }
      p { margin-top: 3px; margin-bottom: 4px; }
      table { border-collapse: collapse; width: 100%; margin: 8px 0; }
      th, td { border: 1px solid rgba(128,128,128,0.3); padding: 5px 8px; text-align: left; }
      th { background-color: rgba(128,128,128,0.15); font-weight: bold; }
      blockquote { border-left: 3px solid rgba(128,128,128,0.35); margin: 6px 0; padding: 2px 0 2px 10px; color: rgba(128,128,128,0.9); }
    </style>
    """

    static func convertMarkdownToHTML(_ markdown: String, repo: String? = nil) -> String {
        // Strip HTML comments (such as Sparkle signature warnings) to prevent unclosed comments from breaking HTML parsing
        var cleanedMarkdown = markdown
        if let regex = commentRegex {
            cleanedMarkdown = regex.stringByReplacingMatches(in: cleanedMarkdown, options: [], range: NSRange(location: 0, length: cleanedMarkdown.utf16.count), withTemplate: "")
        }
        
        var body = ""
        let lines = cleanedMarkdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: .newlines)
        var inCodeBlock = false
        var inList = false
        var inOrderedList = false
        var inTable = false
        var inBlockquote = false
        var tableHeaderCells: [String] = []
        var tableRows: [[String]] = []
        
        func closeBlockquoteIfNeeded() {
            if inBlockquote {
                body += "</blockquote>\n"
                inBlockquote = false
            }
        }
        
        func closeListIfNeeded() {
            if inList {
                body += "</ul>\n"
                inList = false
            }
            if inOrderedList {
                body += "</ol>\n"
                inOrderedList = false
            }
        }
        
        func closeTableIfNeeded() {
            if inTable {
                // NOTE: <table> must come BEFORE <thead>
                body += "<table>\n"
                if !tableHeaderCells.isEmpty {
                    body += "<thead>\n<tr>\n"
                    for cell in tableHeaderCells {
                        body += "<th>\(processInlineMarkdown(cell, repo: repo))</th>\n"
                    }
                    body += "</tr>\n</thead>\n"
                }
                body += "<tbody>\n"
                for row in tableRows {
                    body += "<tr>\n"
                    for cell in row {
                        body += "<td>\(processInlineMarkdown(cell, repo: repo))</td>\n"
                    }
                    body += "</tr>\n"
                }
                body += "</tbody>\n</table>\n"
                inTable = false
                tableHeaderCells = []
                tableRows = []
            }
        }
        
        var i = 0
        while i < lines.count {
            let line = lines[i]
            
            // Code blocks
            if line.trimmed().hasPrefix("```") {
                closeListIfNeeded()
                closeTableIfNeeded()
                closeBlockquoteIfNeeded()
                if inCodeBlock {
                    body += "</code></pre>\n"
                    inCodeBlock = false
                } else {
                    body += "<pre><code>"
                    inCodeBlock = true
                }
                i += 1
                continue
            }
            
            if inCodeBlock {
                body += line.escapingHTML() + "\n"
                i += 1
                continue
            }
            
            let trimmedLine = line.trimmed()
            let cells = parseTableRow(line)
            if let cells, i + 1 < lines.count, let delimiters = parseTableRow(lines[i + 1]),
               delimiters.count == cells.count, delimiters.allSatisfy(isTableDelimiter) {
                closeListIfNeeded()
                closeTableIfNeeded()
                closeBlockquoteIfNeeded()
                inTable = true
                tableHeaderCells = cells
                i += 2
                continue
            }

            if inTable {
                if let cells {
                    tableRows.append(tableHeaderCells.indices.map { $0 < cells.count ? cells[$0] : "" })
                    i += 1
                    continue
                }
                closeTableIfNeeded()
            }

            // Headings
            if trimmedLine.hasPrefix("#") {
                closeListIfNeeded()
                closeTableIfNeeded()
                closeBlockquoteIfNeeded()
                var level = 0
                while level < trimmedLine.count && trimmedLine[trimmedLine.index(trimmedLine.startIndex, offsetBy: level)] == "#" {
                    level += 1
                }
                let remainingText = String(trimmedLine.dropFirst(level)).trimmed()
                if level >= 1 && level <= 6 {
                    body += "<h\(level)>\(processInlineMarkdown(remainingText))</h\(level)>\n"
                    i += 1
                    continue
                }
            }
            
            // Lists
            if trimmedLine.hasPrefix("- ") || trimmedLine.hasPrefix("* ") {
                closeTableIfNeeded()
                if !inList {
                    closeListIfNeeded()
                    body += "<ul>\n"
                    inList = true
                }
                let itemText = String(trimmedLine.dropFirst(2)).trimmed()
                body += "<li>\(processInlineMarkdown(itemText, repo: repo))</li>\n"
                i += 1
                continue
            }
            
            // Ordered Lists
            if let regex = orderedListRegex,
               let match = regex.firstMatch(in: trimmedLine, options: [], range: NSRange(location: 0, length: trimmedLine.utf16.count)) {
                closeTableIfNeeded()
                if !inOrderedList {
                    closeListIfNeeded()
                    body += "<ol>\n"
                    inOrderedList = true
                }
                let r = Range(match.range(at: 1), in: trimmedLine)!
                let itemText = String(trimmedLine[r]).trimmed()
                body += "<li>\(processInlineMarkdown(itemText, repo: repo))</li>\n"
                i += 1
                continue
            }
            
            // Blockquotes
            if trimmedLine.hasPrefix(">") {
                closeListIfNeeded()
                closeTableIfNeeded()
                if !inBlockquote {
                    body += "<blockquote>\n"
                    inBlockquote = true
                }
                var quoteContent = String(trimmedLine.dropFirst())
                if quoteContent.hasPrefix(" ") {
                    quoteContent = String(quoteContent.dropFirst())
                }
                let trimmedContent = quoteContent.trimmed()
                if trimmedContent.isEmpty {
                    body += "<br/>\n"
                } else if trimmedContent.hasPrefix("<") {
                    body += "\(trimmedContent)\n"
                } else {
                    body += "<p>\(processInlineMarkdown(quoteContent, repo: repo))</p>\n"
                }
                i += 1
                continue
            }
            
            closeBlockquoteIfNeeded()
            
            // Preserve raw HTML tags (e.g. <img src="..." />, <div align="center">, <p align="center">, etc.)
            if trimmedLine.hasPrefix("<") {
                closeListIfNeeded()
                closeTableIfNeeded()
                body += "\(trimmedLine)\n"
                i += 1
                continue
            }
            
            // Empty lines
            if trimmedLine.isEmpty {
                closeListIfNeeded()
                closeTableIfNeeded()
                i += 1
                continue
            }
            
            // Paragraph or plain line
            closeListIfNeeded()
            closeTableIfNeeded()
            body += "<p>\(processInlineMarkdown(line, repo: repo))</p>\n"
            i += 1
        }
        
        closeListIfNeeded()
        closeTableIfNeeded()
        closeBlockquoteIfNeeded()
        
        return sanitizeHTML(body)
    }
    
    private static func parseTableRow(_ line: String) -> [String]? {
        let line = line.trimmed()
        var cells: [String] = []
        var cell = ""
        var escaped = false
        var inCode = false
        var endsWithPipe = false

        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            if character == "`" && !escaped {
                if inCode {
                    inCode = false
                } else if line[line.index(after: index)...].contains("`") {
                    inCode = true
                }
                cell.append(character)
                escaped = false
                endsWithPipe = false
                index = line.index(after: index)
                continue
            }

            endsWithPipe = character == "|" && !escaped && !inCode
            if endsWithPipe {
                cells.append(cell.trimmed())
                cell = ""
            } else {
                if character == "|" && escaped {
                    cell.removeLast()
                }
                cell.append(character)
            }
            escaped = inCode ? false : (character == "\\" && !escaped)
            index = line.index(after: index)
        }

        guard !cells.isEmpty else { return nil }
        if line.hasPrefix("|") { cells.removeFirst() }
        if !endsWithPipe { cells.append(cell.trimmed()) }
        return cells.isEmpty ? nil : cells
    }

    private static func isTableDelimiter(_ cell: String) -> Bool {
        let leadingTrimmed = cell.hasPrefix(":") ? cell.dropFirst() : cell[...]
        let dashes = leadingTrimmed.hasSuffix(":") ? leadingTrimmed.dropLast() : leadingTrimmed
        return !dashes.isEmpty && dashes.allSatisfy { $0 == "-" }
    }

    private static func processInlineMarkdown(_ text: String, repo: String? = nil) -> String {
        var result = text
        
        // 0. Temporarily extract raw HTML tags <...> -> placeholders to prevent autolinking inside attributes (e.g. src="https://...")
        var htmlPlaceholders: [String] = []
        if let regex = rawHtmlTagRegex {
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            for match in matches.reversed() {
                guard let fullRange = Range(match.range, in: result) else { continue }
                let tag = String(result[fullRange])
                let placeholder = "%%%MINOHTML_\(htmlPlaceholders.count)%%%"
                htmlPlaceholders.append(tag)
                result.replaceSubrange(fullRange, with: placeholder)
            }
        }
        
        // 1. Temporarily extract inline code `code` -> placeholders to prevent autolinking inside code
        var codePlaceholders: [String] = []
        if let regex = inlineCodeRegex {
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            for match in matches.reversed() {
                guard let textRange = Range(match.range(at: 1), in: result),
                      let fullRange = Range(match.range(at: 0), in: result) else { continue }
                let codeText = String(result[textRange]).escapingHTML()
                let replacement = "<code>\(codeText)</code>"
                let placeholder = "%%%MINOCODE_\(codePlaceholders.count)%%%"
                codePlaceholders.append(replacement)
                result.replaceSubrange(fullRange, with: placeholder)
            }
        }
        
        // 1. Temporarily extract explicit markdown links [text](url) -> placeholders
        var linkPlaceholders: [String] = []
        if let regex = linkRegex {
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            for match in matches.reversed() {
                guard let textRange = Range(match.range(at: 1), in: result),
                      let urlRange = Range(match.range(at: 2), in: result),
                      let fullRange = Range(match.range(at: 0), in: result) else { continue }
                let linkText = String(result[textRange])
                let linkUrl = String(result[urlRange])
                let replacement = "<a href=\"\(linkUrl)\">\(linkText)</a>"
                let placeholder = "%%%MINOLINK_\(linkPlaceholders.count)%%%"
                linkPlaceholders.append(replacement)
                result.replaceSubrange(fullRange, with: placeholder)
            }
        }
        
        // 2. Autolink bare URLs: https://... or http://...
        if let regex = bareUrlRegex {
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            for match in matches.reversed() {
                guard let range = Range(match.range, in: result) else { continue }
                var urlStr = String(result[range])
                
                // Trim trailing punctuation (e.g. '.', ',', ')', ':', ';', '!', '?')
                var trailingPunctuation = ""
                let punctuationChars = CharacterSet(charactersIn: ".,;:!?)]}")
                while let lastChar = urlStr.unicodeScalars.last, punctuationChars.contains(lastChar) {
                    trailingPunctuation = String(urlStr.removeLast()) + trailingPunctuation
                }
                
                guard !urlStr.isEmpty, URL(string: urlStr) != nil else { continue }
                let replacement = "<a href=\"\(urlStr)\">\(urlStr)</a>" + trailingPunctuation
                result.replaceSubrange(range, with: replacement)
            }
        }
        
        // 3. Autolink GitHub mentions: @username
        if let regex = mentionRegex {
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            for match in matches.reversed() {
                guard let fullRange = Range(match.range, in: result),
                      let userRange = Range(match.range(at: 1), in: result) else { continue }
                let username = String(result[userRange])
                let replacement = "<a href=\"https://github.com/\(username)\">@\(username)</a>"
                result.replaceSubrange(fullRange, with: replacement)
            }
        }
        
        // 4. Autolink issue/PR references: #123 (if valid owner/repo)
        if let cleanRepo = (repo?.contains("/") == true && !repo!.contains(":")) ? repo : nil,
           let regex = issueRefRegex {
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            for match in matches.reversed() {
                guard let fullRange = Range(match.range, in: result),
                      let numRange = Range(match.range(at: 1), in: result) else { continue }
                let issueNum = String(result[numRange])
                let replacement = "<a href=\"https://github.com/\(cleanRepo)/issues/\(issueNum)\">#\(issueNum)</a>"
                result.replaceSubrange(fullRange, with: replacement)
            }
        }
        
        // 5. Restore explicit markdown links
        for (index, linkHTML) in linkPlaceholders.enumerated().reversed() {
            result = result.replacingOccurrences(of: "%%%MINOLINK_\(index)%%%", with: linkHTML)
        }
        
        // 6. Restore inline code
        for (index, codeHTML) in codePlaceholders.enumerated().reversed() {
            result = result.replacingOccurrences(of: "%%%MINOCODE_\(index)%%%", with: codeHTML)
        }
        
        // 7. Convert bold: **text** -> <strong>text</strong>
        if let regex = boldRegex {
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            for match in matches.reversed() {
                guard let textRange = Range(match.range(at: 1), in: result),
                      let fullRange = Range(match.range(at: 0), in: result) else { continue }
                let boldText = String(result[textRange])
                let replacement = "<strong>\(boldText)</strong>"
                result.replaceSubrange(fullRange, with: replacement)
            }
        }
        
        // 8. Convert italic: *text* -> <em>text</em>
        if let regex = italicRegex {
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            for match in matches.reversed() {
                guard let textRange = Range(match.range(at: 1), in: result),
                      let fullRange = Range(match.range(at: 0), in: result) else { continue }
                let italicText = String(result[textRange])
                let replacement = "<em>\(italicText)</em>"
                result.replaceSubrange(fullRange, with: replacement)
            }
        }
        
        // 9. Restore raw HTML tags
        for (index, tagHTML) in htmlPlaceholders.enumerated().reversed() {
            result = result.replacingOccurrences(of: "%%%MINOHTML_\(index)%%%", with: tagHTML)
        }
        
        return result
    }
    
    // MARK: - Security Sanitization & Validation
    
    /// Strips trailing `.git` or `.git/` suffix from a repository path without corrupting
    /// legitimate repository names like `owner/.github` or `owner/user.github.io`.
    static func stripGitSuffix(_ path: String) -> String {
        var trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("/") {
            trimmed = String(trimmed.dropLast())
        }
        if trimmed.hasSuffix(".git") {
            return String(trimmed.dropLast(4))
        }
        return trimmed
    }
    
    /// Structural HTML sanitizer that strips executable tags, active content, and dangerous attributes/schemes.
    static func sanitizeHTML(_ html: String) -> String {
        var clean = html
        
        // 1. Remove high-risk executable/embedded tags with their contents
        let dangerousTagPatterns = [
            "<script[\\s\\S]*?</script>",
            "<iframe[\\s\\S]*?</iframe>",
            "<object[\\s\\S]*?</object>",
            "<embed[^>]*>",
            "<applet[\\s\\S]*?</applet>",
            "<form[\\s\\S]*?</form>",
            "<button[\\s\\S]*?</button>",
            "<input[^>]*>",
            "<link[^>]*>",
            "<meta[^>]*>",
            "<style[\\s\\S]*?</style>"
        ]
        
        for pattern in dangerousTagPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
                clean = regex.stringByReplacingMatches(in: clean, options: [], range: NSRange(location: 0, length: clean.utf16.count), withTemplate: "")
            }
        }
        
        // 2. Strip inline event handlers strictly within HTML tags (e.g. <img onload=...>, <a onclick=...>)
        // without corrupting legitimate prose in text/code blocks like "online = true" or "only = false".
        let tagWithEventHandlerPattern = "(?i)<([a-zA-Z0-9]+)\\s+([^>]*?)on[a-z0-9_-]+\\s*=\\s*(?:\"[^\"]*\"|'[^']*'|[^\\s>]+)([^>]*)>"
        if let regex = try? NSRegularExpression(pattern: tagWithEventHandlerPattern) {
            var previous = ""
            while previous != clean {
                previous = clean
                clean = regex.stringByReplacingMatches(in: clean, options: [], range: NSRange(location: 0, length: clean.utf16.count), withTemplate: "<$1 $2 $3>")
            }
        }
        
        // 3. Neutralize dangerous pseudo-protocols in href and src attributes (javascript:, vbscript:, data:, file:)
        let dangerousHrefProtocols = [
            "href\\s*=\\s*[\"']?\\s*javascript:",
            "href\\s*=\\s*[\"']?\\s*vbscript:",
            "href\\s*=\\s*[\"']?\\s*data:",
            "href\\s*=\\s*[\"']?\\s*file:"
        ]
        for proto in dangerousHrefProtocols {
            if let regex = try? NSRegularExpression(pattern: proto, options: .caseInsensitive) {
                clean = regex.stringByReplacingMatches(in: clean, options: [], range: NSRange(location: 0, length: clean.utf16.count), withTemplate: "href=\"about:blank\" data-blocked=\"")
            }
        }
        
        let dangerousSrcProtocols = [
            "src\\s*=\\s*[\"']?\\s*javascript:",
            "src\\s*=\\s*[\"']?\\s*vbscript:",
            "src\\s*=\\s*[\"']?\\s*data:",
            "src\\s*=\\s*[\"']?\\s*file:"
        ]
        for proto in dangerousSrcProtocols {
            if let regex = try? NSRegularExpression(pattern: proto, options: .caseInsensitive) {
                clean = regex.stringByReplacingMatches(in: clean, options: [], range: NSRange(location: 0, length: clean.utf16.count), withTemplate: "src=\"about:blank\" data-blocked=\"")
            }
        }
        
        return clean
    }
    
    /// Sanitizes asset and source archive filenames to prevent path traversal, control characters,
    /// and reserved filesystem characters.
    static func sanitizeFileName(_ rawName: String) -> String {
        var name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Remove directory traversal tokens and normalize separators
        name = name.replacingOccurrences(of: "\\", with: "-")
        name = name.replacingOccurrences(of: "/", with: "-")
        name = name.replacingOccurrences(of: "..", with: "")
        name = name.replacingOccurrences(of: ":", with: "-")
        
        // Filter out ASCII control characters (0...31 and 127 DEL)
        name = name.unicodeScalars.filter { scalar in
            let val = scalar.value
            return val >= 32 && val != 127
        }.map { String($0) }.joined()
        
        // Strip leading/trailing dots and whitespaces
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        
        // Enforce maximum filename length (standard APFS / HFS+ max is 255)
        if name.count > 255 {
            let ext = (name as NSString).pathExtension
            let base = (name as NSString).deletingPathExtension
            let maxBaseLen = ext.isEmpty ? 255 : max(1, 255 - ext.count - 1)
            let trimmedBase = String(base.prefix(maxBaseLen))
            name = ext.isEmpty ? trimmedBase : "\(trimmedBase).\(ext)"
        }
        
        return name.isEmpty ? "downloaded-asset" : name
    }
    
    /// Canonical validation for mino:// URL targets.
    /// Strictly allows:
    /// - 1 component: "cask-name" (or brew:cask-name)
    /// - 2 components: "owner/repo" or "tap/cask"
    /// - 3 components: "owner/tap/cask"
    /// Rejects arbitrary path depth (e.g. a/b/c/d/...), path traversal, shell chars and spaces.
    static func isValidMinoTarget(_ rawTarget: String) -> Bool {
        guard !rawTarget.isEmpty, rawTarget.count <= 256 else { return false }
        
        var target = rawTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        if target.lowercased().hasPrefix("brew:") {
            target = String(target.dropFirst(5))
        }
        guard !target.isEmpty else { return false }
        
        let parts = target.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count >= 1 && parts.count <= 3 else { return false }
        
        let componentRegex = "^[a-zA-Z0-9][a-zA-Z0-9_.-]*$"
        for part in parts {
            let partStr = String(part)
            guard !partStr.isEmpty,
                  partStr != ".",
                  partStr != "..",
                  partStr.range(of: componentRegex, options: .regularExpression) != nil else {
                return false
            }
        }
        return true
    }
    
    /// Computes the cryptographic SHA-256 digest of a local file in lowercase hex format.
    static func computeSHA256(for fileURL: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? handle.close() }
        
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = handle.readData(ofLength: 65_536)
            guard !chunk.isEmpty else { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }
    
    /// Extracts SHA-256 checksums mapped to filenames from release notes or checksum text blocks.
    /// Supports standard formats: sha256sum (`<hash>  <file>`), BSD (`SHA256 (<file>) = <hash>`), and labeled (`<file>: <hash>`).
    static func extractChecksums(from text: String) -> [String: String] {
        var checksums: [String: String] = [:]
        
        // 1. Standard sha256sum format: "<64-hex> [*]<filename>"
        if let regex = try? NSRegularExpression(pattern: "(?i)\\b([a-f0-9]{64})\\s+[*]?([^\\s\\r\\n]+)") {
            let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: text.utf16.count))
            for match in matches {
                if let hashRange = Range(match.range(at: 1), in: text),
                   let fileRange = Range(match.range(at: 2), in: text) {
                    let hash = String(text[hashRange]).lowercased()
                    let file = String(text[fileRange]).lowercased()
                    let cleanFile = (file as NSString).lastPathComponent
                    checksums[cleanFile] = hash
                }
            }
        }
        
        // 2. BSD format: "SHA256 (<filename>) = <64-hex>"
        if let regex = try? NSRegularExpression(pattern: "(?i)SHA256\\s*\\(([^)]+)\\)\\s*=\\s*([a-f0-9]{64})") {
            let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: text.utf16.count))
            for match in matches {
                if let fileRange = Range(match.range(at: 1), in: text),
                   let hashRange = Range(match.range(at: 2), in: text) {
                    let file = String(text[fileRange]).lowercased()
                    let hash = String(text[hashRange]).lowercased()
                    let cleanFile = (file as NSString).lastPathComponent
                    checksums[cleanFile] = hash
                }
            }
        }
        
        return checksums
    }
    
    /// Formats a download count into an elegant, readable string (e.g. "42", "1,420", "12.5k", "2.1M").
    static func formatDownloadCount(_ count: Int) -> String {
        if count >= 1_000_000 {
            let millions = Double(count) / 1_000_000.0
            return String(format: "%.1fM", millions).replacingOccurrences(of: ".0M", with: "M")
        } else if count >= 10_000 {
            let thousands = Double(count) / 1_000.0
            return String(format: "%.1fk", thousands).replacingOccurrences(of: ".0k", with: "k")
        } else {
            let formatter = NumberFormatter()
            formatter.numberStyle = .decimal
            return formatter.string(from: NSNumber(value: count)) ?? "\(count)"
        }
    }
}

extension String {
    func trimmed() -> String {
        return self.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    func escapingHTML() -> String {
        var result = self
        result = result.replacingOccurrences(of: "&", with: "&amp;")
        result = result.replacingOccurrences(of: "<", with: "&lt;")
        result = result.replacingOccurrences(of: ">", with: "&gt;")
        result = result.replacingOccurrences(of: "\"", with: "&quot;")
        result = result.replacingOccurrences(of: "'", with: "&#39;")
        return result
    }
}

extension NSWindow {
    func suckAndClose() {
        guard let appDelegate = NSApp.delegate as? AppDelegate,
              let statusItem = appDelegate.statusItem,
              let buttonWindow = statusItem.button?.window else {
            self.close()
            return
        }
        
        let targetFrame = buttonWindow.frame
        let originalFrame = self.frame
        
        // Ensure alpha is fully opaque initially
        self.alphaValue = 1.0
        
        // Fast, fluid animation
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Constants.defaultAnimationDuration // Fast but visible (user asked for fast)
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut) // Accelerate towards the icon
            
            // Animate frame and alpha
            self.animator().setFrame(targetFrame, display: true)
            self.animator().alphaValue = 0.0
        }, completionHandler: {
            self.close()
            // Reset state in case the window is reused
            self.setFrame(originalFrame, display: false)
            self.alphaValue = 1.0
        })
    }
}

/// Thread-safe rate limiter actor that guarantees a minimum interval between operations across all concurrent workers.
actor GlobalRateLimiter {
    private let minInterval: TimeInterval
    private var nextAvailableDate: Date = .distantPast
    
    init(minInterval: TimeInterval) {
        self.minInterval = minInterval
    }
    
    init(requestsPerSecond: Double) {
        self.minInterval = requestsPerSecond > 0 ? (1.0 / requestsPerSecond) : 0
    }
    
    /// Suspends execution until the global slot is available, guaranteeing spacing across all callers.
    func acquire() async {
        guard minInterval > 0 else { return }
        let now = Date()
        let scheduledTime = max(now, nextAvailableDate)
        nextAvailableDate = scheduledTime.addingTimeInterval(minInterval)
        
        let waitTime = scheduledTime.timeIntervalSince(now)
        if waitTime > 0 {
            try? await Task.sleep(nanoseconds: UInt64(waitTime * 1_000_000_000))
        }
    }
}
