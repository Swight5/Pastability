import CryptoKit
import Foundation
import NaturalLanguage

public enum SmartActionID: String, CaseIterable, Identifiable, Sendable {
    case cleanPDFBreaks
    case stripURLTracking
    case plainTextClean
    case redactSecrets
    case uppercase
    case lowercase
    case titleCase
    case sentenceCase
    case camelCase
    case snakeCase
    case kebabCase
    case prettyJSON
    case minifyJSON
    case decodeJWT
    case base64Decode
    case base64Encode
    case urlDecode
    case urlEncode
    case unixTimestampToDate
    case csvToMarkdownTable
    case stripHTMLTags
    case extractURLs
    case extractEmails
    case sha256Hash
    case summarizeLocal
    case bulletPointsLocal
    case sortLinesUnique

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cleanPDFBreaks: "Clean Broken PDF Line Breaks"
        case .stripURLTracking: "Strip URL Tracking Params"
        case .plainTextClean: "Clean Plain Text & Smart Quotes"
        case .redactSecrets: "Mask API Keys & Secrets"
        case .uppercase: "UPPERCASE"
        case .lowercase: "lowercase"
        case .titleCase: "Title Case"
        case .sentenceCase: "Sentence case"
        case .camelCase: "camelCase"
        case .snakeCase: "snake_case"
        case .kebabCase: "kebab-case"
        case .prettyJSON: "Pretty-Print JSON"
        case .minifyJSON: "Minify JSON"
        case .decodeJWT: "Decode JWT Token Claims"
        case .base64Decode: "Base64 Decode"
        case .base64Encode: "Base64 Encode"
        case .urlDecode: "URL Decode"
        case .urlEncode: "URL Encode"
        case .unixTimestampToDate: "Unix Timestamp → Readable Date"
        case .csvToMarkdownTable: "CSV / TSV → Markdown Table"
        case .stripHTMLTags: "Strip HTML Tags → Plain Text"
        case .extractURLs: "Extract All URLs"
        case .extractEmails: "Extract Email Addresses"
        case .sha256Hash: "SHA-256 Digest Hash"
        case .summarizeLocal: "Local Summarize (On-Device)"
        case .bulletPointsLocal: "Key Bullet Points (On-Device)"
        case .sortLinesUnique: "Sort & Deduplicate Lines"
        }
    }

    public var category: String {
        switch self {
        case .cleanPDFBreaks, .stripURLTracking, .plainTextClean, .redactSecrets, .stripHTMLTags, .sortLinesUnique:
            "Clean & Privacy"
        case .uppercase, .lowercase, .titleCase, .sentenceCase, .camelCase, .snakeCase, .kebabCase:
            "Case"
        case .prettyJSON, .minifyJSON, .decodeJWT, .base64Decode, .base64Encode, .urlDecode, .urlEncode, .unixTimestampToDate, .csvToMarkdownTable, .sha256Hash:
            "Developer & Data"
        case .extractURLs, .extractEmails:
            "Extract"
        case .summarizeLocal, .bulletPointsLocal:
            "On-Device AI"
        }
    }

    public var symbolName: String {
        switch self {
        case .cleanPDFBreaks: "text.alignleft"
        case .stripURLTracking: "link.badge.minus"
        case .plainTextClean: "sparkles"
        case .redactSecrets: "eye.slash"
        case .uppercase, .lowercase, .titleCase, .sentenceCase, .camelCase, .snakeCase, .kebabCase: "textformat"
        case .prettyJSON, .minifyJSON: "curlybraces"
        case .decodeJWT: "key.viewfinder"
        case .base64Decode, .base64Encode: "lock.rectangle"
        case .urlDecode, .urlEncode: "percent"
        case .unixTimestampToDate: "clock.arrow.circlepath"
        case .csvToMarkdownTable: "tablecells"
        case .stripHTMLTags: "chevron.left.slash.chevron.right"
        case .extractURLs: "globe"
        case .extractEmails: "envelope"
        case .sha256Hash: "number.square"
        case .summarizeLocal: "wand.and.stars"
        case .bulletPointsLocal: "list.bullet"
        case .sortLinesUnique: "arrow.up.arrow.down"
        }
    }
}

public struct SnippetItem: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public var title: String
    public var keyword: String
    public var body: String
    public var category: String
    public var useCount: Int

    public init(
        id: UUID = UUID(),
        title: String,
        keyword: String = "",
        body: String,
        category: String = "General",
        useCount: Int = 0
    ) {
        self.id = id
        self.title = title
        self.keyword = keyword
        self.body = body
        self.category = category
        self.useCount = useCount
    }

    /// Expands dynamic placeholders ({{date}}, {{iso_date}}, {{time}}, {{uuid}}, {{clipboard}}) locally.
    public func expanded(clipboard: String = "", now: Date = Date()) -> String {
        let dateFmt = DateFormatter()
        dateFmt.dateStyle = .medium
        dateFmt.timeStyle = .none

        let isoFmt = DateFormatter()
        isoFmt.dateFormat = "yyyy-MM-dd"

        let timeFmt = DateFormatter()
        timeFmt.dateFormat = "h:mm a"

        var out = body
        out = out.replacingOccurrences(of: "{{date}}", with: dateFmt.string(from: now))
        out = out.replacingOccurrences(of: "{{iso_date}}", with: isoFmt.string(from: now))
        out = out.replacingOccurrences(of: "{{time}}", with: timeFmt.string(from: now))
        out = out.replacingOccurrences(of: "{{uuid}}", with: UUID().uuidString.lowercased())
        out = out.replacingOccurrences(of: "{{clipboard}}", with: clipboard)
        return out
    }

    public static let starterSnippets: [SnippetItem] = [
        SnippetItem(
            title: "Daily Note Header",
            keyword: "/today",
            body: "# Notes — {{date}} ({{time}})\n\n- Priority:\n- Follow-ups:\n",
            category: "Writing"
        ),
        SnippetItem(
            title: "Markdown Code Block (Wrap Clipboard)",
            keyword: "/code",
            body: "```\n{{clipboard}}\n```",
            category: "Developer"
        ),
        SnippetItem(
            title: "Quick Follow-Up Email",
            keyword: "/followup",
            body: "Hi there,\n\nFollowing up on our note from {{date}} — let me know if you need anything else on my end.\n\nBest,",
            category: "Work"
        ),
        SnippetItem(
            title: "Fresh UUID v4",
            keyword: "/uuid",
            body: "{{uuid}}",
            category: "Developer"
        )
    ]
}

public enum SensitiveDataDetector {
    private static let patterns: [(name: String, regex: String)] = [
        ("API Key", #"(?:sk|pk|rk)_(?:live|test|proj|ant)_[A-Za-z0-9_\-]{12,}"#),
        ("OpenAI / Anthropic Key", #"sk-[A-Za-z0-9_\-]{20,}"#),
        ("GitHub Token", #"gh[pousr]_[A-Za-z0-9]{20,}"#),
        ("AWS Access Key", #"AKIA[0-9A-Z]{16}"#),
        ("JWT Token", #"eyJ[A-Za-z0-9_\-]{10,}\.eyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}"#),
        ("Bearer Secret", #"Bearer\s+[A-Za-z0-9_\-\.=]{18,}"#)
    ]

    public static func containsSensitiveSecret(_ text: String) -> Bool {
        guard text.count >= 16 else { return false }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        for p in patterns {
            if let rx = try? NSRegularExpression(pattern: p.regex),
               rx.firstMatch(in: text, range: range) != nil {
                return true
            }
        }
        return false
    }

    public static func redact(_ text: String) -> String {
        var result = text
        for p in patterns {
            guard let rx = try? NSRegularExpression(pattern: p.regex) else { continue }
            let ns = result as NSString
            let matches = rx.matches(in: result, range: NSRange(location: 0, length: ns.length))
            for m in matches.reversed() {
                guard let swiftRange = Range(m.range, in: result) else { continue }
                let token = String(result[swiftRange])
                let head = token.prefix(5)
                let tail = token.suffix(4)
                result.replaceSubrange(swiftRange, with: "\(head)••••••\(tail)")
            }
        }
        return result
    }
}

public enum SmartPasteEngine {
    private static let trackingParams: Set<String> = [
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content", "utm_id", "utm_name",
        "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "yclid", "twclid",
        "mc_cid", "mc_eid", "igshid", "igsh", "si", "ref", "ref_src", "ref_url",
        "spm", "feature", "pp", "ved", "ei", "sxsrf", "_hsenc", "_hsmi", "mkt_tok"
    ]

    /// Suggests the most contextually useful one-click smart action for any clip.
    public static func recommendedAction(for item: ClipItem) -> SmartActionID {
        let text = item.textContent.trimmingCharacters(in: .whitespacesAndNewlines)
        if SensitiveDataDetector.containsSensitiveSecret(text) {
            if isJWT(text) { return .decodeJWT }
            return .redactSecrets
        }
        if item.kind == .link { return .stripURLTracking }
        if item.codeLanguage == "JSON" { return .prettyJSON }
        if isUnixTimestamp(text) { return .unixTimestampToDate }
        if looksLikeCSV(text) { return .csvToMarkdownTable }
        if text.contains("\n") && text.count > 120 { return .cleanPDFBreaks }
        return .plainTextClean
    }

    public static func apply(_ action: SmartActionID, to input: String) -> String {
        switch action {
        case .cleanPDFBreaks: return cleanPDFLineBreaks(input)
        case .stripURLTracking: return stripTrackingParameters(from: input)
        case .plainTextClean: return cleanPlainText(input)
        case .redactSecrets: return SensitiveDataDetector.redact(input)
        case .uppercase: return input.uppercased()
        case .lowercase: return input.lowercased()
        case .titleCase: return input.localizedCapitalized
        case .sentenceCase: return toSentenceCase(input)
        case .camelCase: return toCamelCase(input)
        case .snakeCase: return toDelimitedCase(input, separator: "_")
        case .kebabCase: return toDelimitedCase(input, separator: "-")
        case .prettyJSON: return formatJSON(input, pretty: true)
        case .minifyJSON: return formatJSON(input, pretty: false)
        case .decodeJWT: return decodeJWT(input)
        case .base64Decode: return decodeBase64(input)
        case .base64Encode: return Data(input.utf8).base64EncodedString()
        case .urlDecode: return input.removingPercentEncoding ?? input
        case .urlEncode: return input.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? input
        case .unixTimestampToDate: return formatUnixTimestamp(input)
        case .csvToMarkdownTable: return csvToMarkdownTable(input)
        case .stripHTMLTags: return stripHTMLTags(input)
        case .extractURLs: return extractURLs(from: input)
        case .extractEmails: return extractEmails(from: input)
        case .sha256Hash: return ClipClassifier.sha256Hex(Data(input.utf8))
        case .summarizeLocal: return localSummarize(input, maxSentences: 3)
        case .bulletPointsLocal: return localBulletPoints(input, maxBullets: 5)
        case .sortLinesUnique: return sortUniqueLines(input)
        }
    }

    public static func isJWT(_ text: String) -> Bool {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".")
        return parts.count == 3 && parts[0].hasPrefix("eyJ") && parts[1].hasPrefix("eyJ")
    }

    public static func decodeJWT(_ token: String) -> String {
        let parts = token.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".")
        guard parts.count >= 2 else { return token }

        func decodePart(_ raw: Substring) -> String {
            var s = String(raw)
                .replacingOccurrences(of: "-", with: "+")
                .replacingOccurrences(of: "_", with: "/")
            let rem = s.count % 4
            if rem > 0 { s += String(repeating: "=", count: 4 - rem) }
            guard let data = Data(base64Encoded: s),
                  let str = String(data: data, encoding: .utf8) else { return String(raw) }
            return formatJSON(str, pretty: true)
        }

        return "// JWT HEADER\n\(decodePart(parts[0]))\n\n// JWT PAYLOAD\n\(decodePart(parts[1]))"
    }

    public static func decodeBase64(_ text: String) -> String {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = Data(base64Encoded: cleaned),
              let decoded = String(data: data, encoding: .utf8)
        else { return text }
        return decoded
    }

    public static func isUnixTimestamp(_ text: String) -> Bool {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (s.count == 10 || s.count == 13), s.allSatisfy(\.isNumber),
              let v = Double(s) else { return false }
        let sec = s.count == 13 ? v / 1000.0 : v
        return sec >= 946_684_800 && sec <= 4_102_444_800 // year 2000..2100
    }

    public static func formatUnixTimestamp(_ text: String) -> String {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw = Double(s) else { return text }
        let sec = s.count >= 13 ? raw / 1000.0 : raw
        let date = Date(timeIntervalSince1970: sec)
        let local = DateFormatter()
        local.dateStyle = .full
        local.timeStyle = .long
        let iso = ISO8601DateFormatter()
        return "Local: \(local.string(from: date))\nUTC:   \(iso.string(from: date))"
    }

    public static func looksLikeCSV(_ text: String) -> Bool {
        let lines = text.split(whereSeparator: \.isNewline)
        guard lines.count >= 2 else { return false }
        let firstCommas = lines[0].filter { $0 == "," }.count
        let firstTabs = lines[0].filter { $0 == "\t" }.count
        return firstCommas >= 2 || firstTabs >= 2
    }

    public static func csvToMarkdownTable(_ text: String) -> String {
        let lines = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard lines.count >= 2 else { return text }

        let delim: Character = lines[0].contains("\t") ? "\t" : ","
        let rows = lines.map { line in
            line.split(separator: delim, omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
        }
        let colCount = rows.map(\.count).max() ?? 0
        guard colCount >= 2 else { return text }

        func pad(_ row: [String]) -> String {
            var padded = row
            while padded.count < colCount { padded.append("") }
            return "| " + padded.joined(separator: " | ") + " |"
        }

        let header = pad(rows[0])
        let sep = "| " + Array(repeating: "---", count: colCount).joined(separator: " | ") + " |"
        let body = rows.dropFirst().map(pad)
        return ([header, sep] + body).joined(separator: "\n")
    }

    public static func stripHTMLTags(_ text: String) -> String {
        let withoutScripts = text.replacingOccurrences(
            of: "<(script|style)[^>]*>[\\s\\S]*?</\\1>",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        let stripped = withoutScripts.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        return cleanPlainText(stripped)
    }

    public static func toSentenceCase(_ text: String) -> String {
        let lower = text.lowercased()
        var out = ""
        var capitalizeNext = true
        for ch in lower {
            if capitalizeNext && ch.isLetter {
                out.append(ch.uppercased())
                capitalizeNext = false
            } else {
                out.append(ch)
            }
            if ch == "." || ch == "!" || ch == "?" || ch == "\n" {
                capitalizeNext = true
            }
        }
        return out
    }

    public static func cleanPDFLineBreaks(_ text: String) -> String {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let dehyphenated = normalized.replacingOccurrences(
            of: "([A-Za-z])-\\n([a-z])",
            with: "$1$2",
            options: .regularExpression
        )
        let paragraphs = dehyphenated.components(separatedBy: "\n\n")
        let cleaned = paragraphs.map { para -> String in
            let lines = para.split(separator: "\n", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            var result: [String] = []
            for line in lines where !line.isEmpty {
                let isBullet = line.hasPrefix("•") || line.hasPrefix("- ") || line.hasPrefix("* ")
                if isBullet || result.isEmpty {
                    result.append(line)
                } else if let last = result.last,
                          last.hasSuffix(":") || last.hasPrefix("•") || last.hasPrefix("- ") || last.hasPrefix("* ") {
                    result.append(line)
                } else {
                    result[result.count - 1] += " " + line
                }
            }
            return result.joined(separator: "\n")
        }
        return cleaned
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
            .replacingOccurrences(of: "[ \\t]{2,}", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func stripTrackingParameters(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let cleanedSingle = stripTrackingFromSingleURL(trimmed) {
            return cleanedSingle
        }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return text
        }
        let nsText = text as NSString
        let matches = detector.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        var output = text
        for match in matches.reversed() {
            guard let range = Range(match.range, in: output) else { continue }
            let candidate = String(output[range])
            if let clean = stripTrackingFromSingleURL(candidate) {
                output.replaceSubrange(range, with: clean)
            }
        }
        return output
    }

    private static func stripTrackingFromSingleURL(_ urlString: String) -> String? {
        guard var components = URLComponents(string: urlString),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else { return nil }
        if let items = components.queryItems {
            let filtered = items.filter { item in
                let key = item.name.lowercased()
                return !trackingParams.contains(key) && !key.hasPrefix("utm_")
            }
            components.queryItems = filtered.isEmpty ? nil : filtered
        }
        return components.string ?? urlString
    }

    public static func cleanPlainText(_ text: String) -> String {
        let replacements: [(String, String)] = [
            ("\u{2018}", "'"), ("\u{2019}", "'"),
            ("\u{201C}", "\""), ("\u{201D}", "\""),
            ("\u{2014}", " - "), ("\u{2013}", "-"),
            ("\u{00A0}", " "), ("\u{200B}", ""), ("\u{FEFF}", "")
        ]
        var s = text
        for (old, new) in replacements {
            s = s.replacingOccurrences(of: old, with: new)
        }
        return s
            .replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func splitWords(_ text: String) -> [String] {
        let spaced = text.replacingOccurrences(
            of: "([a-z0-9])([A-Z])",
            with: "$1 $2",
            options: .regularExpression
        )
        return spaced
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    public static func toCamelCase(_ text: String) -> String {
        let words = splitWords(text)
        guard let first = words.first else { return text }
        let rest = words.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }
        return first.lowercased() + rest.joined()
    }

    public static func toDelimitedCase(_ text: String, separator: String) -> String {
        let words = splitWords(text)
        guard !words.isEmpty else { return text }
        return words.map { $0.lowercased() }.joined(separator: separator)
    }

    public static func formatJSON(_ text: String, pretty: Bool) -> String {
        guard let data = text.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data)
        else { return text }
        let options: JSONSerialization.WritingOptions = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        guard let encoded = try? JSONSerialization.data(withJSONObject: object, options: options),
              let str = String(data: encoded, encoding: .utf8)
        else { return text }
        return str
    }

    public static func extractURLs(from text: String) -> String {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return text
        }
        let ns = text as NSString
        let urls = detector.matches(in: text, range: NSRange(location: 0, length: ns.length))
            .compactMap { $0.url?.absoluteString }
        let unique = Array(NSOrderedSet(array: urls)).compactMap { $0 as? String }
        return unique.isEmpty ? text : unique.joined(separator: "\n")
    }

    public static func extractEmails(from text: String) -> String {
        let pattern = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let ns = text as NSString
        let found = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range) }
        let unique = Array(NSOrderedSet(array: found)).compactMap { $0 as? String }
        return unique.isEmpty ? text : unique.joined(separator: "\n")
    }

    public static func sortUniqueLines(_ text: String) -> String {
        let lines = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let uniqueSorted = Array(Set(lines)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return uniqueSorted.joined(separator: "\n")
    }

    public static func localSummarize(_ text: String, maxSentences: Int = 3) -> String {
        let sentences = splitSentences(text)
        guard sentences.count > maxSentences else { return text.trimmingCharacters(in: .whitespacesAndNewlines) }

        let ranked = rankSentences(sentences)
        let chosenIndices = Set(ranked.prefix(maxSentences).map(\.index))
        return sentences.enumerated()
            .filter { chosenIndices.contains($0.offset) }
            .map(\.element)
            .joined(separator: " ")
    }

    public static func localBulletPoints(_ text: String, maxBullets: Int = 5) -> String {
        let sentences = splitSentences(text)
        guard !sentences.isEmpty else { return text }
        let ranked = rankSentences(sentences)
        let chosenIndices = Set(ranked.prefix(maxBullets).map(\.index))
        return sentences.enumerated()
            .filter { chosenIndices.contains($0.offset) }
            .map { "• \($0.element)" }
            .joined(separator: "\n")
    }

    private static func splitSentences(_ text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var results: [String] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let s = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { results.append(s) }
            return true
        }
        return results
    }

    private static let stopWords: Set<String> = [
        "the", "and", "for", "that", "with", "this", "from", "have", "are", "was", "were",
        "been", "will", "would", "could", "should", "into", "about", "there", "their", "your",
        "you", "our", "but", "not", "all", "can", "just", "more", "also", "than", "then", "when"
    ]

    private static func rankSentences(_ sentences: [String]) -> [(index: Int, score: Double)] {
        var freq: [String: Int] = [:]
        let wordSets: [[String]] = sentences.map { sentence in
            let words = sentence.lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { $0.count >= 3 && !stopWords.contains($0) }
            for w in words { freq[w, default: 0] += 1 }
            return words
        }
        return sentences.indices.map { idx in
            let words = wordSets[idx]
            let salience = words.reduce(0.0) { $0 + Double(freq[$1, default: 0]) } / Double(max(words.count, 1))
            let leadBoost = idx == 0 ? 1.25 : 1.0
            return (idx, salience * leadBoost)
        }
        .sorted { $0.score > $1.score }
    }
}
