import AppKit
import PastabilityCore
import SwiftUI

enum Motion {
    /// Hover, press and small state changes.
    static let snap = Animation.spring(response: 0.22, dampingFraction: 0.82)
    /// Panels, selection and layout.
    static let glide = Animation.spring(response: 0.34, dampingFraction: 0.86)
    /// The folded corner. Slightly loose, like paper.
    static let peel = Animation.spring(response: 0.32, dampingFraction: 0.58)
    /// The notch stretching into the shelf, with a touch of give at the end.
    static let unfold = Animation.spring(response: 0.42, dampingFraction: 0.78)
    /// Cards dealt from the middle out to the sides.
    static let deal = Animation.spring(response: 0.5, dampingFraction: 0.76)
    /// And back. Quicker, and it settles without a bounce.
    static let fold = Animation.spring(response: 0.32, dampingFraction: 0.95)
}

// MARK: - Color

enum Brand {
    static let ink = Color(hex: 0x141312)
    static let paper = Color(hex: 0xF6F3EC)
    static let orange = Color(hex: 0xE87E24)
    static let orangeDeep = Color(hex: 0x994C0C)
    static let orangeLit = Color(hex: 0xF08D36)
    static let cobalt = Color(hex: 0x2473D8)
    static let crimson = Color(hex: 0xC9372C)
}

extension Color {
    nonisolated init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    nonisolated init(_ color: ParsedColor) {
        self.init(red: color.red, green: color.green, blue: color.blue, opacity: color.alpha)
    }

    static func workspace(_ hex: String) -> Color {
        ClipClassifier.parseColor(hex).map { Color($0) } ?? Brand.cobalt
    }
}

/// Everything that sits on a slip takes its colors from the slip's tone,
/// so one view works on dark ink and on the lit paper of the selected clip.
/// Text colors keep at least 4.5:1 contrast on every surface of their tone.
nonisolated struct SlipTone: Sendable, Equatable {
    let isPaper: Bool
    let surface: Color
    let surfaceHover: Color
    let well: Color
    let fill: Color
    let fillHover: Color
    let hairline: Color
    let text: Color
    let secondary: Color
    let tertiary: Color
    let link: Color
    let danger: Color
    let success: Color

    static let ink = SlipTone(
        isPaper: false,
        surface: Color(hex: 0x1E1C1A),
        surfaceHover: Color(hex: 0x292623),
        well: Color(hex: 0x0D0C0B),
        fill: Color(hex: 0xF6F3EC).opacity(0.09),
        fillHover: Color(hex: 0xF6F3EC).opacity(0.17),
        hairline: Color(hex: 0xF6F3EC).opacity(0.10),
        text: Color(hex: 0xF6F3EC),
        secondary: Color(hex: 0xB8B1A7),
        tertiary: Color(hex: 0x969087),
        link: Color(hex: 0x7DB2F8),
        danger: Color(hex: 0xF2877C),
        success: Color(hex: 0x5FD49B)
    )

    static let paper = SlipTone(
        isPaper: true,
        surface: Color(hex: 0xF6F3EC),
        surfaceHover: Color(hex: 0xF6F3EC),
        well: Color(hex: 0xE9E4D9),
        fill: Color(hex: 0x141312).opacity(0.07),
        fillHover: Color(hex: 0x141312).opacity(0.14),
        hairline: Color(hex: 0x141312).opacity(0.13),
        text: Color(hex: 0x141312),
        secondary: Color(hex: 0x5A544D),
        tertiary: Color(hex: 0x6E675F),
        link: Color(hex: 0x1B5CB0),
        danger: Color(hex: 0xB02E24),
        success: Color(hex: 0x18704A)
    )

    func syntax(_ kind: SyntaxTokenKind) -> Color {
        switch kind {
        case .plain: text
        case .keyword: isPaper ? Color(hex: 0xA34B06) : Color(hex: 0xF2A05C)
        case .string: success
        case .comment: tertiary
        case .number: link
        case .typeName: isPaper ? Color(hex: 0x7A5600) : Color(hex: 0xF2CC78)
        }
    }

    func highlighted(code: String, size: CGFloat) -> AttributedString {
        var result = AttributedString()
        for token in SyntaxHighlighter.tokenize(code) {
            var part = AttributedString(token.text)
            part.foregroundColor = syntax(token.kind)
            part.font = .system(size: size, design: .monospaced)
            result.append(part)
        }
        return result
    }

    /// Marks search terms the way a highlighter pen would.
    func marked(_ source: String, terms: [String]) -> AttributedString {
        var result = AttributedString(source)
        for term in terms where term.count >= 2 {
            var start = source.startIndex
            while let range = source.range(of: term, options: .caseInsensitive, range: start..<source.endIndex) {
                if let marked = Range(range, in: result) {
                    result[marked].backgroundColor = Color(hex: 0xE87E24).opacity(isPaper ? 0.38 : 0.34)
                }
                start = range.upperBound
            }
        }
        return result
    }
}

private nonisolated struct SlipToneKey: EnvironmentKey {
    static let defaultValue = SlipTone.ink
}

extension EnvironmentValues {
    nonisolated var slipTone: SlipTone {
        get { self[SlipToneKey.self] }
        set { self[SlipToneKey.self] = newValue }
    }
}

// MARK: - The folded corner

/// A rounded rectangle whose top-right corner can be folded over, like the slip in the logo.
/// `peel` runs from 0 (flat) to 1 (fully folded).
nonisolated struct SlipShape: Shape {
    var radius: CGFloat
    var fold: CGFloat
    var peel: CGFloat

    var animatableData: CGFloat {
        get { peel }
        set { peel = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let limit = min(rect.width, rect.height) / 2
        let r = min(radius, limit)
        let cut = min(r + (fold - r) * peel, limit)
        // Flat: the control point sits in the corner. Folded: it sits on the diagonal, making a straight cut.
        let control = CGPoint(x: rect.maxX - cut / 2 * peel, y: rect.minY + cut / 2 * peel)

        var path = Path()
        path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + cut), control: control)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// The part of the corner that folded over.
nonisolated struct SlipFlap: Shape {
    var radius: CGFloat
    var fold: CGFloat
    var peel: CGFloat

    var animatableData: CGFloat {
        get { peel }
        set { peel = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard peel > 0.02 else { return Path() }
        let limit = min(rect.width, rect.height) / 2
        let r = min(radius, limit)
        let cut = min(r + (fold - r) * peel, limit)
        let top = CGPoint(x: rect.maxX - cut, y: rect.minY)
        let side = CGPoint(x: rect.maxX, y: rect.minY + cut)
        let middle = CGPoint(x: (top.x + side.x) / 2, y: (top.y + side.y) / 2)
        let tip = CGPoint(
            x: middle.x + (top.x - middle.x) * peel,
            y: middle.y + (side.y - middle.y) * peel
        )
        var path = Path()
        path.move(to: top)
        path.addArc(tangent1End: tip, tangent2End: side, radius: cut * 0.22)
        path.addLine(to: side)
        path.closeSubpath()
        return path
    }
}

// MARK: - Dates

enum ClipDate {
    static func short(_ date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return date.formatted(date: .omitted, time: .shortened) }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        if let weekAgo = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)), date >= weekAgo, date < now {
            return date.formatted(.dateTime.weekday(.wide))
        }
        if calendar.isDate(date, equalTo: now, toGranularity: .year) {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    /// Short enough for a card: "now", "6m", "3h", then the day.
    static func age(_ date: Date, now: Date = Date()) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 1 { return "now" }
        if minutes < 60 { return "\(minutes)m" }
        if Calendar.current.isDate(date, inSameDayAs: now) { return "\(minutes / 60)h" }
        return short(date, now: now)
    }

    static func full(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}
