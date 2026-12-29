import CryptoKit
import Foundation

public enum ClipKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case text
    case link
    case code
    case color
    case image
    case screenshot
    case file

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .text: "Text"
        case .link: "Links"
        case .code: "Code"
        case .color: "Colors"
        case .image: "Images"
        case .screenshot: "Screenshots"
        case .file: "Files"
        }
    }

    /// The kind of gallery this belongs in. Screenshots are images too.
    public var gallery: ClipKind { self == .screenshot ? .image : self }

    /// For one clip: "Link saved".
    public var singularName: String {
        switch self {
        case .text: "Text"
        case .link: "Link"
        case .code: "Code"
        case .color: "Color"
        case .image: "Image"
        case .screenshot: "Screenshot"
        case .file: "File"
        }
    }

    public var symbolName: String {
        switch self {
        case .text: "doc.plaintext"
        case .link: "link"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .color: "paintpalette"
        case .image: "photo"
        case .screenshot: "camera.viewfinder"
        case .file: "folder"
        }
    }
}

public enum DateRangeFilter: String, CaseIterable, Identifiable, Sendable {
    case allTime
    case today
    case last7Days
    case last30Days
    case older

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .allTime: "All Time"
        case .today: "Today"
        case .last7Days: "7 Days"
        case .last30Days: "30 Days"
        case .older: "Archive"
        }
    }

    public func includes(_ date: Date, relativeTo now: Date = Date()) -> Bool {
        let cal = Calendar.current
        switch self {
        case .allTime:
            return true
        case .today:
            return cal.isDate(date, inSameDayAs: now)
        case .last7Days:
            guard let cutoff = cal.date(byAdding: .day, value: -7, to: now) else { return true }
            return date >= cutoff
        case .last30Days:
            guard let cutoff = cal.date(byAdding: .day, value: -30, to: now) else { return true }
            return date >= cutoff
        case .older:
            guard let cutoff = cal.date(byAdding: .day, value: -30, to: now) else { return false }
            return date < cutoff
        }
    }
}

public enum ClipSortOrder: String, CaseIterable, Identifiable, Sendable {
    case newest
    case recentlyUsed
    case mostUsed
    case oldest

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .newest: "Newest Copied"
        case .recentlyUsed: "Recently Pasted"
        case .mostUsed: "Most Reused"
        case .oldest: "Oldest First"
        }
    }
}

public struct ParsedColor: Codable, Sendable, Equatable, Hashable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
        self.alpha = min(max(alpha, 0), 1)
    }

    public var hexString: String {
        let r = Int(round(red * 255))
        let g = Int(round(green * 255))
        let b = Int(round(blue * 255))
        if alpha < 0.999 {
            let a = Int(round(alpha * 255))
            return String(format: "#%02X%02X%02X%02X", r, g, b, a)
        }
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    public var rgbString: String {
        let r = Int(round(red * 255))
        let g = Int(round(green * 255))
        let b = Int(round(blue * 255))
        if alpha < 0.999 {
            return String(format: "rgba(%d, %d, %d, %.2f)", r, g, b, alpha)
        }
        return "rgb(\(r), \(g), \(b))"
    }

    /// Worked out in whole numbers, so halves round the same way here, on Windows and Linux and in a browser.
    public var hslString: String {
        let (r, g, b) = (Self.byte(red), Self.byte(green), Self.byte(blue))
        let high = max(r, g, b), low = min(r, g, b), sum = high + low, span = high - low
        guard span > 0 else { return "hsl(0, 0%, \(Int((sum * 100 / 510).rounded()))%)" }
        let turn = high == r ? 60 * (g - b) / span : high == g ? 60 * (b - r) / span + 120 : 60 * (r - g) / span + 240
        let strength = 100 * span / (255 - abs(sum - 255))
        return "hsl(\(Int((turn + 360).rounded()) % 360), \(Int(strength.rounded()))%, \(Int((sum * 100 / 510).rounded()))%)"
    }

    private static func byte(_ value: Double) -> Double { (min(max(value, 0), 1) * 255).rounded() }
}

public struct WorkspaceItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: UUID
    public var name: String
    public var accentHex: String
    public var symbolName: String
    /// The sticker on this gallery, by name. Older files don't have one.
    public var sticker: String?

    public init(
        id: UUID = UUID(),
        name: String,
        accentHex: String = "#2473D8",
        symbolName: String = "tray.full.fill",
        sticker: String? = nil
    ) {
        self.id = id
        self.name = name
        self.accentHex = accentHex
        self.symbolName = symbolName
        self.sticker = sticker
    }

    public static let starterWorkspaces: [WorkspaceItem] = [
        WorkspaceItem(name: "Work", accentHex: "#2473D8", symbolName: "briefcase.fill", sticker: "briefcase"),
        WorkspaceItem(name: "Dev", accentHex: "#E87E24", symbolName: "terminal.fill", sticker: "robot"),
        WorkspaceItem(name: "Design", accentHex: "#C9372C", symbolName: "paintpalette.fill", sticker: "brush"),
        WorkspaceItem(name: "Drops", accentHex: "#2EC47A", symbolName: "tray.and.arrow.down.fill", sticker: "box")
    ]
}

public struct ClipItem: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public var createdAt: Date
    public var lastUsedAt: Date
    public var kind: ClipKind
    public var title: String
    public var textContent: String
    public var ocrText: String?
    public var imageFileName: String?
    public var imageWidth: Int?
    public var imageHeight: Int?
    public var filePaths: [String]
    public var sourceAppName: String?
    public var sourceBundleID: String?
    public var codeLanguage: String?
    public var parsedColor: ParsedColor?
    public var isPinned: Bool
    public var tags: [String]
    public var pasteCount: Int
    public var workspaceID: UUID?
    public var contentHash: String

    enum CodingKeys: String, CodingKey {
        case id, createdAt, lastUsedAt, kind, title, textContent, ocrText
        case imageFileName, imageWidth, imageHeight, filePaths, sourceAppName
        case sourceBundleID, codeLanguage, parsedColor, isPinned, tags, pasteCount, workspaceID, contentHash
    }

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        lastUsedAt: Date = Date(),
        kind: ClipKind,
        title: String,
        textContent: String = "",
        ocrText: String? = nil,
        imageFileName: String? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        filePaths: [String] = [],
        sourceAppName: String? = nil,
        sourceBundleID: String? = nil,
        codeLanguage: String? = nil,
        parsedColor: ParsedColor? = nil,
        isPinned: Bool = false,
        tags: [String] = [],
        pasteCount: Int = 0,
        workspaceID: UUID? = nil,
        contentHash: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
        self.kind = kind
        self.title = title
        self.textContent = textContent
        self.ocrText = ocrText
        self.imageFileName = imageFileName
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.filePaths = filePaths
        self.sourceAppName = sourceAppName
        self.sourceBundleID = sourceBundleID
        self.codeLanguage = codeLanguage
        self.parsedColor = parsedColor
        self.isPinned = isPinned
        self.tags = tags
        self.pasteCount = pasteCount
        self.workspaceID = workspaceID
        self.contentHash = contentHash ?? ClipClassifier.sha256Hex(Data((kind.rawValue + ":" + textContent + filePaths.joined(separator: "|")).utf8))
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.createdAt = try c.decode(Date.self, forKey: .createdAt)
        self.lastUsedAt = try c.decode(Date.self, forKey: .lastUsedAt)
        self.kind = try c.decode(ClipKind.self, forKey: .kind)
        self.title = try c.decode(String.self, forKey: .title)
        self.textContent = try c.decodeIfPresent(String.self, forKey: .textContent) ?? ""
        self.ocrText = try c.decodeIfPresent(String.self, forKey: .ocrText)
        self.imageFileName = try c.decodeIfPresent(String.self, forKey: .imageFileName)
        self.imageWidth = try c.decodeIfPresent(Int.self, forKey: .imageWidth)
        self.imageHeight = try c.decodeIfPresent(Int.self, forKey: .imageHeight)
        self.filePaths = try c.decodeIfPresent([String].self, forKey: .filePaths) ?? []
        self.sourceAppName = try c.decodeIfPresent(String.self, forKey: .sourceAppName)
        self.sourceBundleID = try c.decodeIfPresent(String.self, forKey: .sourceBundleID)
        self.codeLanguage = try c.decodeIfPresent(String.self, forKey: .codeLanguage)
        self.parsedColor = try c.decodeIfPresent(ParsedColor.self, forKey: .parsedColor)
        self.isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        self.tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        self.pasteCount = try c.decodeIfPresent(Int.self, forKey: .pasteCount) ?? 0
        self.workspaceID = try c.decodeIfPresent(UUID.self, forKey: .workspaceID)
        self.contentHash = try c.decode(String.self, forKey: .contentHash)
    }

    public var previewLine: String {
        let base = !textContent.isEmpty ? textContent : (ocrText ?? title)
        let compact = base
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if compact.count <= 220 {
            return compact.isEmpty ? title : compact
        }
        return String(compact.prefix(220)) + "…"
    }

    public var searchableCorpus: String {
        [
            title,
            textContent,
            ocrText ?? "",
            sourceAppName ?? "",
            codeLanguage ?? "",
            parsedColor?.hexString ?? "",
            filePaths.map { URL(fileURLWithPath: $0).lastPathComponent }.joined(separator: " "),
            tags.joined(separator: " ")
        ]
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
    }

    public var wordCount: Int {
        let content = textContent.isEmpty ? (ocrText ?? "") : textContent
        return content.split { $0.isWhitespace || $0.isNewline }.count
    }

    /// Timeline section bucket label (Pinned, Today, Yesterday, This Week, or formatted Month Year)
    public func timelineSectionTitle(relativeTo now: Date = Date()) -> String {
        if isPinned { return "Pinned" }
        let cal = Calendar.current
        if cal.isDate(createdAt, inSameDayAs: now) { return "Today" }
        if let yesterday = cal.date(byAdding: .day, value: -1, to: now),
           cal.isDate(createdAt, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        if let weekAgo = cal.date(byAdding: .day, value: -7, to: now), createdAt >= weekAgo {
            return "This Week"
        }
        let fmt = DateFormatter()
        fmt.dateFormat = "MMMM yyyy"
        return fmt.string(from: createdAt)
    }
}

public enum ClipClassifier {
    public static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func classifyText(
        _ rawText: String,
        sourceAppName: String? = nil,
        sourceBundleID: String? = nil
    ) -> ClipItem {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let hash = sha256Hex(Data(("text:" + rawText).utf8))

        if let color = parseColor(trimmed) {
            return ClipItem(
                kind: .color,
                title: color.hexString,
                textContent: trimmed,
                sourceAppName: sourceAppName,
                sourceBundleID: sourceBundleID,
                parsedColor: color,
                contentHash: hash
            )
        }

        if isSingleURL(trimmed), let url = URL(string: trimmed) {
            let host = url.host() ?? trimmed
            let path = url.path.isEmpty || url.path == "/" ? "" : url.path
            let title = host.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression) + (path.isEmpty ? "" : " · \(path.prefix(36))")
            return ClipItem(
                kind: .link,
                title: title,
                textContent: trimmed,
                sourceAppName: sourceAppName,
                sourceBundleID: sourceBundleID,
                contentHash: hash
            )
        }

        if let language = detectCodeLanguage(rawText) {
            let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? language
            return ClipItem(
                kind: .code,
                title: String(firstLine.prefix(64)),
                textContent: rawText,
                sourceAppName: sourceAppName,
                sourceBundleID: sourceBundleID,
                codeLanguage: language,
                contentHash: hash
            )
        }

        let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? "Text Clip"
        return ClipItem(
            kind: .text,
            title: String(firstLine.prefix(68)),
            textContent: rawText,
            sourceAppName: sourceAppName,
            sourceBundleID: sourceBundleID,
            contentHash: hash
        )
    }

    public static func isSingleURL(_ text: String) -> Bool {
        guard !text.isEmpty,
              !text.contains(where: \.isWhitespace),
              let url = URL(string: text),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host(),
              host.contains(".")
        else { return false }
        return true
    }

    public static func parseColor(_ text: String) -> ParsedColor? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.count <= 48 else { return nil }

        if s.hasPrefix("#") {
            let hex = String(s.dropFirst())
            guard hex.allSatisfy(\.isHexDigit) else { return nil }
            switch hex.count {
            case 3:
                let chars = Array(hex)
                guard let r = Int(String([chars[0], chars[0]]), radix: 16),
                      let g = Int(String([chars[1], chars[1]]), radix: 16),
                      let b = Int(String([chars[2], chars[2]]), radix: 16) else { return nil }
                return ParsedColor(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
            case 6:
                guard let v = UInt64(hex, radix: 16) else { return nil }
                return ParsedColor(
                    red: Double((v >> 16) & 0xFF) / 255,
                    green: Double((v >> 8) & 0xFF) / 255,
                    blue: Double(v & 0xFF) / 255
                )
            case 8:
                guard let v = UInt64(hex, radix: 16) else { return nil }
                return ParsedColor(
                    red: Double((v >> 24) & 0xFF) / 255,
                    green: Double((v >> 16) & 0xFF) / 255,
                    blue: Double((v >> 8) & 0xFF) / 255,
                    alpha: Double(v & 0xFF) / 255
                )
            default:
                return nil
            }
        }

        let lower = s.lowercased()
        if (lower.hasPrefix("rgb(") || lower.hasPrefix("rgba(")) && lower.hasSuffix(")") {
            let inside = lower
                .drop(while: { $0 != "(" })
                .dropFirst()
                .dropLast()
            let parts = inside.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 3 || parts.count == 4,
               let r = Double(parts[0]), let g = Double(parts[1]), let b = Double(parts[2]),
               (0...255).contains(r), (0...255).contains(g), (0...255).contains(b) {
                let a = parts.count == 4 ? (Double(parts[3]) ?? 1.0) : 1.0
                return ParsedColor(red: r / 255, green: g / 255, blue: b / 255, alpha: a)
            }
        }

        if lower.hasPrefix("hsl(") && lower.hasSuffix(")") {
            let inside = lower.dropFirst(4).dropLast()
            let parts = inside.split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "%", with: "")
            }
            if parts.count == 3,
               let h = Double(parts[0]), let sat = Double(parts[1]), let light = Double(parts[2]) {
                return hslToRGB(h: h, s: sat / 100.0, l: light / 100.0)
            }
        }

        return nil
    }

    private static func hslToRGB(h: Double, s: Double, l: Double) -> ParsedColor {
        let c = (1 - abs(2 * l - 1)) * s
        let hp = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60.0
        let x = c * (1 - abs(hp.truncatingRemainder(dividingBy: 2) - 1))
        let (r1, g1, b1): (Double, Double, Double) = switch Int(hp) {
        case 0: (c, x, 0)
        case 1: (x, c, 0)
        case 2: (0, c, x)
        case 3: (0, x, c)
        case 4: (x, 0, c)
        default: (c, 0, x)
        }
        let m = l - c / 2
        return ParsedColor(red: r1 + m, green: g1 + m, blue: b1 + m)
    }

    public static func detectCodeLanguage(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 12 else { return nil }

        if (trimmed.hasPrefix("{") && trimmed.hasSuffix("}")) || (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")) {
            if let data = trimmed.data(using: .utf8),
               (try? JSONSerialization.jsonObject(with: data)) != nil {
                return "JSON"
            }
        }

        if trimmed.hasPrefix("<") && trimmed.hasSuffix(">") && (trimmed.contains("</") || trimmed.contains("/>")) {
            if trimmed.lowercased().contains("<svg") { return "SVG" }
            return "HTML"
        }

        var scores: [String: Int] = [:]
        let lines = trimmed.split(whereSeparator: \.isNewline)

        func bump(_ lang: String, _ weight: Int = 2) {
            scores[lang, default: 0] += weight
        }

        if trimmed.contains("import SwiftUI") || trimmed.contains("import Foundation") || trimmed.contains("func ") && trimmed.contains("->") { bump("Swift", 4) }
        if trimmed.contains("@MainActor") || trimmed.contains("@Observable") || trimmed.contains("struct ") && trimmed.contains(": ") { bump("Swift", 3) }
        if trimmed.contains("guard let ") || trimmed.contains("if let ") { bump("Swift", 3) }

        if trimmed.contains("def ") && trimmed.contains(":") { bump("Python", 4) }
        if trimmed.contains("from ") && trimmed.contains(" import ") { bump("Python", 3) }
        if trimmed.contains("elif ") || trimmed.contains("__init__") { bump("Python", 3) }

        if trimmed.contains("const ") || trimmed.contains("export function") || trimmed.contains("=> {") { bump("TypeScript", 3) }
        if trimmed.contains("interface ") && trimmed.contains("{") { bump("TypeScript", 3) }
        if trimmed.contains("console.log(") || trimmed.contains("async function ") { bump("JavaScript", 3) }

        if trimmed.contains("fn ") && (trimmed.contains("let mut ") || trimmed.contains("-> Result<")) { bump("Rust", 4) }
        if trimmed.contains("package main") || trimmed.contains("func (") && trimmed.contains("fmt.") { bump("Go", 4) }

        let upper = trimmed.uppercased()
        if upper.contains("SELECT ") && upper.contains(" FROM ") { bump("SQL", 4) }
        if upper.contains("CREATE TABLE ") || upper.contains("INSERT INTO ") { bump("SQL", 4) }

        if trimmed.hasPrefix("#!/bin/") || trimmed.hasPrefix("curl ") || trimmed.contains(" && ") && (trimmed.contains("sudo ") || trimmed.contains("grep ") || trimmed.contains("echo ")) {
            bump("Shell", 4)
        }

        if trimmed.contains("{") && trimmed.contains("}") && trimmed.contains(":") && trimmed.contains(";") && (trimmed.contains("display:") || trimmed.contains("color:") || trimmed.contains("padding:")) {
            bump("CSS", 4)
        }

        if let best = scores.max(by: { $0.value < $1.value }), best.value >= 3 {
            return best.key
        }

        let codeSignals = ["{", "}", "()", "=>", "==", "!=", "return ", "import "]
        let hitCount = codeSignals.filter { trimmed.contains($0) }.count
        if lines.count >= 2 && hitCount >= 3 {
            return "Code"
        }

        return nil
    }

    public static func smartTitleFromOCR(_ ocrText: String, fallbackFileName: String? = nil) -> String {
        let lines = ocrText
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 4 }

        for line in lines.prefix(6) {
            let alphaCount = line.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
            if alphaCount >= 4 && line.count <= 56 {
                return line
            }
        }
        if let first = lines.first {
            return String(first.prefix(52))
        }
        if let fallbackFileName {
            return URL(fileURLWithPath: fallbackFileName).deletingPathExtension().lastPathComponent
        }
        return "Screenshot"
    }
}
