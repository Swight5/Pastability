import AppKit
import PastabilityCore
import SwiftUI

enum PastabilityMotion {
    static let fluid = Animation.spring(response: 0.32, dampingFraction: 0.90)
    static let snappy = Animation.spring(response: 0.22, dampingFraction: 0.88)
    static let stamp = Animation.spring(response: 0.28, dampingFraction: 0.74)
}

enum PastabilityDateFormat {
    private static let cardFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d · h:mm a"
        return f
    }()

    private static let fullFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d, yyyy · h:mm:ss a"
        return f
    }()

    private static let timeOnlyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    static func cardStamp(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return "TODAY · \(timeOnlyFormatter.string(from: date))"
        }
        if Calendar.current.isDateInYesterday(date) {
            return "YESTERDAY · \(timeOnlyFormatter.string(from: date))"
        }
        return cardFormatter.string(from: date).uppercased()
    }

    static func fullStamp(_ date: Date) -> String {
        fullFormatter.string(from: date)
    }
}

/// Custom SwiftUI Shape directly echoing the Pastability "Folded Copy-Slip P" logo:
/// crisp rounded card with a 45° snipped top-right dog-ear corner.
nonisolated struct DogEarCardShape: InsettableShape {
    var cornerRadius: CGFloat = 14
    var foldSize: CGFloat = 18
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> DogEarCardShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let r = min(cornerRadius, min(insetRect.width, insetRect.height) / 3)
        let f = min(foldSize, min(insetRect.width, insetRect.height) / 3)
        var p = Path()
        p.move(to: CGPoint(x: insetRect.minX + r, y: insetRect.minY))
        p.addLine(to: CGPoint(x: insetRect.maxX - f, y: insetRect.minY))
        p.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.minY + f))
        p.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: insetRect.maxX - r, y: insetRect.maxY), control: CGPoint(x: insetRect.maxX, y: insetRect.maxY))
        p.addLine(to: CGPoint(x: insetRect.minX + r, y: insetRect.maxY))
        p.addQuadCurve(to: CGPoint(x: insetRect.minX, y: insetRect.maxY - r), control: CGPoint(x: insetRect.minX, y: insetRect.maxY))
        p.addLine(to: CGPoint(x: insetRect.minX, y: insetRect.minY + r))
        p.addQuadCurve(to: CGPoint(x: insetRect.minX + r, y: insetRect.minY), control: CGPoint(x: insetRect.minX, y: insetRect.minY))
        p.closeSubpath()
        return p
    }
}

/// Matching peeled corner triangle that folds inward on DogEarCardShape — straight from our logo mark.
nonisolated struct DogEarFoldTriangle: Shape {
    var foldSize: CGFloat = 18

    func path(in rect: CGRect) -> Path {
        let f = min(foldSize, min(rect.width, rect.height) / 3)
        var p = Path()
        p.move(to: CGPoint(x: rect.maxX - f, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - f, y: rect.minY + f))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + f))
        p.closeSubpath()
        return p
    }
}

enum PastabilityTheme {
    // Exact finalized Folded Copy-Slip P brand palette
    static let archivalInk = Color(red: 20 / 255, green: 19 / 255, blue: 18 / 255)      // #141312
    static let inkCharcoal = Color(red: 16 / 255, green: 16 / 255, blue: 18 / 255)      // #101012
    static let studioPaper = Color(red: 246 / 255, green: 243 / 255, blue: 236 / 255)   // #F6F3EC
    static let draftingPutty = Color(red: 234 / 255, green: 227 / 255, blue: 214 / 255) // #EAE3D6
    static let warmDeskMauve = Color(red: 156 / 255, green: 139 / 255, blue: 142 / 255) // #9C8B8E
    static let cobaltLabel = Color(red: 36 / 255, green: 115 / 255, blue: 216 / 255)    // #2473D8
    static let craftOrange = Color(red: 232 / 255, green: 126 / 255, blue: 36 / 255)    // #E87E24
    static let shearCrimson = Color(red: 201 / 255, green: 55 / 255, blue: 44 / 255)    // #C9372C
    static let emeraldMint = Color(red: 46 / 255, green: 196 / 255, blue: 122 / 255)

    // Obsidian pure-black darkroom surfaces
    static let obsidianCanvas = Color.black
    static let obsidianCard = Color(red: 17 / 255, green: 17 / 255, blue: 19 / 255)
    static let obsidianCardHover = Color(red: 24 / 255, green: 24 / 255, blue: 28 / 255)
    static let obsidianElevated = Color(red: 29 / 255, green: 29 / 255, blue: 34 / 255)

    static func surface(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.black : studioPaper
    }

    static func chromeSurface(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 10 / 255, green: 10 / 255, blue: 12 / 255) : Color(red: 241 / 255, green: 236 / 255, blue: 226 / 255)
    }

    static func cardSurface(for scheme: ColorScheme) -> Color {
        scheme == .dark ? obsidianCard : Color.white
    }

    static func subtleSurface(for scheme: ColorScheme) -> Color {
        scheme == .dark ? obsidianElevated : draftingPutty
    }

    static func primaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? studioPaper : archivalInk
    }

    static func secondaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? warmDeskMauve.opacity(0.92) : Color(red: 92 / 255, green: 86 / 255, blue: 80 / 255)
    }

    static func border(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.10) : archivalInk.opacity(0.22)
    }

    static func strongBorder(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.22) : archivalInk.opacity(0.82)
    }

    static func badgeColor(for kind: ClipKind) -> Color {
        switch kind {
        case .text: warmDeskMauve
        case .link: cobaltLabel
        case .code: Color(red: 148 / 255, green: 104 / 255, blue: 240 / 255)
        case .color: craftOrange
        case .image: emeraldMint
        case .screenshot: shearCrimson
        case .file: cobaltLabel
        }
    }

    static func foldColor(for item: ClipItem, isSelected: Bool) -> Color {
        if item.isPinned { return craftOrange }
        if isSelected { return cobaltLabel }
        switch item.kind {
        case .screenshot: return shearCrimson
        case .link, .file: return cobaltLabel
        case .color: return craftOrange
        case .image: return emeraldMint
        default: return warmDeskMauve.opacity(0.55)
        }
    }

    static func syntaxColor(for kind: SyntaxTokenKind, scheme: ColorScheme) -> Color {
        switch kind {
        case .plain: studioPaper
        case .keyword: craftOrange
        case .string: emeraldMint
        case .comment: warmDeskMauve.opacity(0.75)
        case .number: Color(red: 108 / 255, green: 176 / 255, blue: 255 / 255)
        case .typeName: Color(red: 242 / 255, green: 204 / 255, blue: 120 / 255)
        }
    }

    static func highlightedAttributedString(for code: String, scheme: ColorScheme, fontSize: CGFloat = 11.0) -> AttributedString {
        var result = AttributedString()
        for token in SyntaxHighlighter.tokenize(code) {
            var part = AttributedString(token.text)
            part.foregroundColor = syntaxColor(for: token.kind, scheme: scheme)
            part.font = .system(size: fontSize, weight: token.kind == .keyword ? .semibold : .regular, design: .monospaced)
            result.append(part)
        }
        return result
    }

    static func keywordHighlighted(_ text: String, terms: [String], scheme: ColorScheme) -> AttributedString {
        var attr = AttributedString(text)
        guard !terms.isEmpty else { return attr }
        let lower = text.lowercased()
        for rawTerm in terms where rawTerm.count >= 2 {
            let term = rawTerm.lowercased()
            var searchStart = lower.startIndex
            while searchStart < lower.endIndex,
                  let range = lower.range(of: term, range: searchStart..<lower.endIndex) {
                if let attrStart = AttributedString.Index(range.lowerBound, within: attr),
                   let attrEnd = AttributedString.Index(range.upperBound, within: attr) {
                    attr[attrStart..<attrEnd].backgroundColor = craftOrange.opacity(0.35)
                    attr[attrStart..<attrEnd].foregroundColor = studioPaper
                }
                searchStart = range.upperBound
            }
        }
        return attr
    }
}
