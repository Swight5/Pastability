import Foundation

/// One color on the wall. Its serial is its place, so it never changes.
public struct AtlasColor: Identifiable, Sendable, Hashable {
    /// 1 to 5,400.
    public let number: Int
    public let color: ParsedColor

    public var id: Int { number }
    public var serial: String { ColorAtlas.serial(number) }
    public var hexString: String { color.hexString }
    public var column: Int { (number - 1) % ColorAtlas.columns }
    public var row: Int { (number - 1) / ColorAtlas.columns }
    public var name: String { ColorAtlas.name(of: number) }
}

/// 5,400 colors on one wall: 72 hues across and 75 rows down, from loud to faint, then grays and the named colors of the web.
/// `design/colors.mjs` makes it once for every platform.
public enum ColorAtlas {
    public struct Room: Sendable, Equatable {
        public let name: String
        public let rows: Range<Int>
    }

    public static let columns = ColorAtlasData.columns
    public static let rooms: [Room] = {
        var start = 0
        return ColorAtlasData.rooms.map { room in
            defer { start += room.rows }
            return Room(name: room.name, rows: start..<(start + room.rows))
        }
    }()
    public static let hueNames = ColorAtlasData.hues

    /// 0xRRGGBB for every color, in serial order.
    public static let codes: [UInt32] = {
        let digits = Array(ColorAtlasData.hex.utf8.filter { $0 > 32 })
        func value(_ byte: UInt8) -> UInt32 { UInt32(byte > 57 ? byte - 55 : byte - 48) }
        return stride(from: 0, to: digits.count, by: 6).map { at in digits[at..<(at + 6)].reduce(0) { $0 << 4 | value($1) } }
    }()
    public static let rows = codes.count / columns
    public static var count: Int { codes.count }

    private static let labs = codes.map { ParsedColor(rgb: $0).lab }

    public static func serial(_ number: Int) -> String { String(format: "PB-%04d", number) }

    public static func color(_ number: Int) -> AtlasColor? {
        guard codes.indices.contains(number - 1) else { return nil }
        return AtlasColor(number: number, color: ParsedColor(rgb: codes[number - 1]))
    }

    public static func color(column: Int, row: Int) -> AtlasColor? {
        guard (0..<columns).contains(column), (0..<rows).contains(row) else { return nil }
        return color(row * columns + column + 1)
    }

    /// The color on the wall that looks most like this one.
    public static func nearest(to color: ParsedColor) -> AtlasColor {
        let target = color.lab
        var best = 0, distance = Double.infinity
        for (index, lab) in labs.enumerated() {
            let l = lab.l - target.l, a = lab.a - target.a, b = lab.b - target.b
            let next = l * l + a * a + b * b
            if next < distance { (best, distance) = (index, next) }
        }
        return self.color(best + 1)!
    }

    /// The word for a hue in degrees.
    public static func hueName(_ degrees: Double) -> String {
        let count = hueNames.count
        return hueNames[Int(((degrees + 180 / Double(count)).truncatingRemainder(dividingBy: 360)) / (360 / Double(count))) % count]
    }

    public static func name(of number: Int) -> String {
        let column = (number - 1) % columns, row = (number - 1) / columns
        guard let room = rooms.first(where: { $0.rows.contains(row) }) else { return "" }
        let place = row - room.rows.lowerBound
        switch room.name {
        case "Named":
            return ColorAtlasData.named[place * columns + column]
        case "Grays":
            let shade = ColorAtlasData.shades[column * ColorAtlasData.shades.count / columns]
            return shade + ["", " Warm", " Cool"][place] + " Gray"
        default:
            let shade = ColorAtlasData.shades[place * ColorAtlasData.shades.count / room.rows.count]
            return "\(shade) \(room.name) \(hueName(Double(column) * 360 / Double(columns)))"
        }
    }

    /// Everything a search means, or nil when it means everything. Finds serials, words, and the closest match to a color code.
    public static func matches(for query: String) -> Set<Int>? {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return nil }
        if text.hasPrefix("pb-") || text.allSatisfy(\.isNumber), let number = Int(text.replacingOccurrences(of: "pb-", with: "")), text.count < 6 || text.hasPrefix("pb-") {
            return color(number) == nil ? [] : [number]
        }
        if text.count >= 3, text.hasPrefix("#") || text.contains("(") || (text.count == 6 && text.allSatisfy(\.isHexDigit)), let color = ParsedColor(hex: text) {
            return [nearest(to: color).number]
        }
        let words = text.replacingOccurrences(of: "grey", with: "gray").split(separator: " ")
        return Set((1...count).filter { number in
            let name = searchNames[number - 1]
            return words.allSatisfy { name.contains($0) }
        })
    }

    private static let searchNames: [String] = (1...count).map { number in
        let row = (number - 1) / columns
        return name(of: number).lowercased() + " " + (rooms.first { $0.rows.contains(row) }?.name.lowercased() ?? "")
    }
}

/// A color you collected with a pin, or mixed yourself. It gets a serial of its own.
public struct ColorPin: Identifiable, Codable, Sendable, Equatable {
    public enum Origin: String, Codable, Sendable {
        /// Picked up from somewhere on the screen.
        case screen
        /// Taken from the wall.
        case wall
        /// Mixed by hand.
        case mixed
    }

    public let id: UUID
    /// The number in "MY-0007". Never given out twice.
    public let number: Int
    public var hex: String
    public var name: String
    public var note: String
    public var origin: Origin
    /// The app it was picked from.
    public var sourceAppName: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(), number: Int, hex: String, name: String, note: String = "",
        origin: Origin = .mixed, sourceAppName: String? = nil, createdAt: Date = Date()
    ) {
        self.id = id
        self.number = number
        self.hex = hex
        self.name = name
        self.note = note
        self.origin = origin
        self.sourceAppName = sourceAppName
        self.createdAt = createdAt
    }

    public var serial: String { Self.serial(number) }
    public var color: ParsedColor { ParsedColor(hex: hex) ?? ParsedColor(red: 0, green: 0, blue: 0) }
    public static func serial(_ number: Int) -> String { String(format: "MY-%04d", number) }

    /// A name to start from: the closest color on the wall, without its loudness.
    public static func suggestedName(for color: ParsedColor) -> String {
        let close = ColorAtlas.nearest(to: color)
        guard close.name.split(separator: " ").count == 3, let first = close.name.split(separator: " ").first, let last = close.name.split(separator: " ").last else { return close.name }
        return "\(first) \(last)"
    }
}

/// Your colors, and the next number to give out. Kept apart, so deleting the newest pin doesn't free its serial.
public struct ColorCollection: Codable, Sendable, Equatable {
    public private(set) var pins: [ColorPin]
    public private(set) var nextNumber: Int

    public init(pins: [ColorPin] = []) {
        self.pins = pins
        self.nextNumber = (pins.map(\.number).max() ?? 0) + 1
    }

    @discardableResult
    public mutating func add(hex: String, name: String, note: String = "", origin: ColorPin.Origin, sourceAppName: String? = nil, now: Date = Date()) -> ColorPin {
        let pin = ColorPin(number: nextNumber, hex: hex, name: name, note: note, origin: origin, sourceAppName: sourceAppName, createdAt: now)
        nextNumber += 1
        pins.insert(pin, at: 0)
        return pin
    }

    public mutating func update(_ pin: ColorPin) {
        if let index = pins.firstIndex(where: { $0.id == pin.id }) { pins[index] = pin }
    }

    public mutating func remove(_ id: UUID) { pins.removeAll { $0.id == id } }

    /// Puts back a pin that was just deleted, where it was.
    public mutating func restore(_ pin: ColorPin, at index: Int) {
        guard !pins.contains(where: { $0.id == pin.id }) else { return }
        pins.insert(pin, at: min(max(index, 0), pins.count))
    }

    /// Adds the pins from a backup that are missing here. A serial that is taken by now is replaced with a new one.
    @discardableResult
    public mutating func merge(_ other: ColorCollection) -> Int {
        let ids = Set(pins.map(\.id))
        let missing = other.pins.filter { !ids.contains($0.id) }
        nextNumber = max(nextNumber, other.nextNumber)
        for pin in missing {
            let isTaken = pins.contains { $0.number == pin.number }
            pins.append(ColorPin(
                id: pin.id, number: isTaken ? nextNumber : pin.number, hex: pin.hex, name: pin.name, note: pin.note,
                origin: pin.origin, sourceAppName: pin.sourceAppName, createdAt: pin.createdAt
            ))
            if isTaken { nextNumber += 1 }
        }
        pins.sort { $0.createdAt > $1.createdAt }
        return missing.count
    }

    public func matching(_ query: String) -> [ColorPin] {
        let words = query.lowercased().split(separator: " ")
        guard !words.isEmpty else { return pins }
        return pins.filter { pin in
            let text = "\(pin.serial) \(pin.hex) \(pin.name) \(pin.note) \(pin.sourceAppName ?? "")".lowercased()
            return words.allSatisfy { text.contains($0) }
        }
    }
}
