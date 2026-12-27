import AppKit
import SwiftUI

extension Doodle {
    /// One part, ready to draw.
    struct Part {
        let path: CGPath
        let fill: CGColor?
        let width: CGFloat
        let stroke: CGColor
    }

    /// Four drawings of every sticker, each with its own shaky hand. Shown in turn, the lines seem to boil.
    static let frames = 4
    private static var drawn: [Doodle: [[Part]]] = [:]

    private var drawings: [[Part]] {
        if let made = Self.drawn[self] { return made }
        let parts = DoodleArt.parts[self] ?? []
        let made = (0..<Self.frames).map { frame in
            var hand = Hand(seed: UInt64(frame + 1) &* 7919 &+ UInt64(rawValue.utf8.reduce(0) { $0 &* 31 &+ Int($1) & 0xFFFF }))
            return parts.map { part in
                Part(
                    path: Self.path(part.d) { hand.shake($0, by: 0.42) },
                    fill: part.fill.map(Self.ink), width: part.width, stroke: Self.ink(part.stroke)
                )
            }
        }
        Self.drawn[self] = made
        return made
    }

    private static func ink(_ key: Character) -> CGColor {
        let hex = DoodleArt.inks[key] ?? 0
        return CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    /// Reads the few path commands the drawings use: M, L, Q, C and Z, all absolute.
    private static func path(_ text: String, _ move: (CGPoint) -> CGPoint) -> CGPath {
        let path = CGMutablePath()
        var command: Character = "M", numbers: [CGFloat] = []
        var seen: [[CGFloat]: CGPoint] = [:]
        func flush() {
            // The same point is shaken the same way each time, so corners stay closed.
            let points = stride(from: 0, to: numbers.count - 1, by: 2).map { at -> CGPoint in
                let point = CGPoint(x: numbers[at], y: numbers[at + 1])
                let place = [point.x, point.y]
                if let known = seen[place] { return known }
                let moved = move(point)
                seen[place] = moved
                return moved
            }
            numbers = []
            switch command {
            case "M": if let first = points.first { path.move(to: first) }
                points.dropFirst().forEach { path.addLine(to: $0) }
            case "L": points.forEach { path.addLine(to: $0) }
            case "Q": for at in stride(from: 0, to: points.count - 1, by: 2) { path.addQuadCurve(to: points[at + 1], control: points[at]) }
            case "C": for at in stride(from: 0, to: points.count - 2, by: 3) { path.addCurve(to: points[at + 2], control1: points[at], control2: points[at + 1]) }
            default: break
            }
        }
        var number = ""
        func finishNumber() {
            if let value = Double(number) { numbers.append(value) }
            number = ""
        }
        for character in text {
            if character.isLetter {
                finishNumber()
                flush()
                command = character
                if character == "Z" { path.closeSubpath() }
            } else if character == " " {
                finishNumber()
            } else {
                number.append(character)
            }
        }
        finishNumber()
        flush()
        return path
    }

    /// Draws the sticker into a square. The paper edge keeps ink lines readable on black.
    func draw(in context: CGContext, size: CGFloat, frame: Int = 0, edge: Bool = true) {
        context.saveGState()
        context.scaleBy(x: size / 54, y: size / 54)
        context.translateBy(x: 3, y: 3)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let parts = drawings[frame % Self.frames]
        if edge {
            let paper = Self.ink("p")
            context.setStrokeColor(paper)
            context.setFillColor(paper)
            for part in parts {
                context.setLineWidth(part.width + 5)
                context.addPath(part.path)
                context.drawPath(using: part.fill == nil ? .stroke : .fillStroke)
            }
        }
        for part in parts {
            context.setLineWidth(part.width)
            context.setStrokeColor(part.stroke)
            if let fill = part.fill { context.setFillColor(fill) }
            context.addPath(part.path)
            context.drawPath(using: part.fill == nil ? .stroke : .fillStroke)
        }
        context.restoreGState()
    }

    /// For menus, tabs and other places that only take pictures.
    func image(size: CGFloat, edge: Bool = true) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            MainActor.assumeIsolated { draw(in: context, size: size, edge: edge) }
            return true
        }
        image.accessibilityDescription = title
        return image
    }

    var title: String {
        switch self {
        case .mappin: "Map pin"
        default: rawValue.prefix(1).uppercased() + rawValue.dropFirst()
        }
    }

    /// The ones offered for galleries of your own.
    static let choices: [Doodle] = [
        .folder, .briefcase, .pencil, .robot, .brush, .headphones, .cash, .book, .coffee, .gamepad, .heart, .star, .bolt, .rocket,
        .camera, .globe, .cart, .bulb, .flame, .plane, .key, .house, .music, .chat, .trophy, .leaf, .ghost, .cat, .calendar, .box, .sparkle, .magnifier
    ]
}

/// A small, repeatable source of unsteadiness.
private struct Hand {
    var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    private mutating func next() -> CGFloat {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return CGFloat(state % 2001) / 1000 - 1
    }
    mutating func shake(_ point: CGPoint, by amount: CGFloat) -> CGPoint { CGPoint(x: point.x + next() * amount, y: point.y + next() * amount) }
}

/// A sticker. While `isLively`, its lines are redrawn a few times a second, like a hand-drawn cartoon.
struct DoodleView: View {
    let doodle: Doodle
    var size: CGFloat = 24
    var edge = true
    var isLively = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if isLively, !reduceMotion {
                TimelineView(.periodic(from: .now, by: 0.11)) { time in
                    picture(Int(time.date.timeIntervalSinceReferenceDate / 0.11) % Doodle.frames)
                }
            } else {
                picture(0)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func picture(_ frame: Int) -> some View {
        Canvas { context, _ in
            context.withCGContext { doodle.draw(in: $0, size: size, frame: frame, edge: edge) }
        }
    }
}

/// A sticker that perks up under the pointer: it grows, tilts and its lines come alive.
struct PerkyDoodle: View {
    let doodle: Doodle
    var size: CGFloat = 24
    var edge = true
    var isOn = false
    var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DoodleView(doodle: doodle, size: size, edge: edge, isLively: isHovered)
            .scaleEffect(isHovered && !reduceMotion ? 1.18 : 1)
            .rotationEffect(.degrees(reduceMotion ? 0 : (isHovered ? -9 : (isOn ? -4 : 0))))
            .animation(reduceMotion ? nil : Motion.pop, value: isHovered)
            .animation(reduceMotion ? nil : Motion.pop, value: isOn)
    }
}
