import Foundation

public struct KeyModifiers: OptionSet, Codable, Sendable, Hashable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public init(from decoder: Decoder) throws { rawValue = try decoder.singleValueContainer().decode(UInt8.self) }
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public static let control = KeyModifiers(rawValue: 1)
    public static let option = KeyModifiers(rawValue: 2)
    public static let shift = KeyModifiers(rawValue: 4)
    public static let command = KeyModifiers(rawValue: 8)

    /// In the order Mac menus use.
    public var symbols: String {
        [(KeyModifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")].filter { contains($0.0) }.map(\.1).joined()
    }
}

/// A key and what is held with it. The key is a place on the keyboard, so it works in every language.
public struct KeyCombo: Codable, Sendable, Hashable {
    public var keyCode: UInt16
    public var modifiers: KeyModifiers

    public init(_ keyCode: UInt16, _ modifiers: KeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

/// Everything that can be started from anywhere on the Mac.
public enum ShortcutAction: String, Codable, Sendable, CaseIterable, Identifiable {
    case shelf, shelfToo, studio, screenText, pickColor, pasteNext
    /// Holds the keys for 1 to 9 together: the modifiers are what counts.
    case quickPaste

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .shelf: "Open or close the shelf"
        case .shelfToo: "The shelf, second way"
        case .studio: "Open or close the studio"
        case .screenText: "Copy text from the screen"
        case .pickColor: "Copy a color from the screen"
        case .pasteNext: "Paste next in the queue"
        case .quickPaste: "Paste a recent clip, 1 to 9"
        }
    }
}

public struct ShortcutMap: Codable, Sendable, Equatable {
    public private(set) var combos: [ShortcutAction: KeyCombo]

    /// Key codes for 1 to 9 on every Mac keyboard.
    public static let digitKeys: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]

    public static let standard = ShortcutMap(combos: [
        .shelf: KeyCombo(9, [.control, .command]), .shelfToo: KeyCombo(45, [.control, .command]), .studio: KeyCombo(5, [.control, .command]),
        .screenText: KeyCombo(17, [.control, .command]), .pickColor: KeyCombo(35, [.control, .command]), .pasteNext: KeyCombo(11, [.control, .command]),
        .quickPaste: KeyCombo(18, [.control, .command])
    ])

    public init(combos: [ShortcutAction: KeyCombo]) { self.combos = combos }

    /// Saved by name. An action from a newer version is skipped, and one this file doesn't know yet gets its usual keys.
    public init(from decoder: Decoder) throws {
        let saved = try decoder.singleValueContainer().decode([String: KeyCombo?].self)
        combos = Self.standard.combos
        for (name, combo) in saved {
            guard let action = ShortcutAction(rawValue: name) else { continue }
            combos[action] = combo
        }
        // A key someone chose wins over a usual one that arrived with an update.
        for (action, combo) in combos where !saved.keys.contains(action.rawValue) {
            if combos.contains(where: { $0.key != action && Self.clash($0.key, $0.value, action, combo) }) { combos[action] = nil }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.map { ($0.rawValue, combos[$0]) }))
    }

    public subscript(action: ShortcutAction) -> KeyCombo? { combos[action] }

    /// Two actions want the same press. 1 to 9 count as nine presses.
    private static func clash(_ a: ShortcutAction, _ comboA: KeyCombo, _ b: ShortcutAction, _ comboB: KeyCombo) -> Bool {
        guard comboA.modifiers == comboB.modifiers else { return false }
        let keysA = a == .quickPaste ? digitKeys : [comboA.keyCode], keysB = b == .quickPaste ? digitKeys : [comboB.keyCode]
        return keysA.contains(where: keysB.contains)
    }

    public func owner(of combo: KeyCombo, besides action: ShortcutAction) -> ShortcutAction? {
        ShortcutAction.allCases.first { other in
            guard other != action, let taken = combos[other] else { return false }
            return Self.clash(other, taken, action, combo)
        }
    }

    public enum Outcome: Equatable, Sendable {
        case saved
        /// Saved, with something worth knowing.
        case savedWithNote(String)
        /// Saved. The action that had these keys got the old ones in return.
        case swapped(ShortcutAction)
        case refused(String)
    }

    @discardableResult
    public mutating func set(_ combo: KeyCombo?, for action: ShortcutAction) -> Outcome {
        guard let combo else {
            combos[action] = nil
            return .saved
        }
        if action == .quickPaste, !Self.digitKeys.contains(combo.keyCode) { return .refused("Hold your keys and press any number from 1 to 9.") }
        let verdict = Self.judge(combo, for: action)
        if case .refused = verdict { return verdict }
        if let owner = owner(of: combo, besides: action) {
            let old = combos[action]
            combos[action] = combo
            // Nine keys don't fit where one was, so that swap leaves the other action without keys.
            let fits = old.map { owner != .quickPaste || Self.digitKeys.contains($0.keyCode) } ?? false
            combos[owner] = fits ? old : nil
            return .swapped(owner)
        }
        combos[action] = combo
        return verdict
    }

    /// Whether macOS and other apps leave these keys alone.
    public static func judge(_ combo: KeyCombo, for action: ShortcutAction = .shelf) -> Outcome {
        let held = combo.modifiers
        let isFunctionKey = functionKeys.contains(combo.keyCode)
        if let owner = reserved[combo] { return .refused("macOS uses that to \(owner). Try another key.") }
        if held.isDisjoint(with: [.control, .option, .command]) {
            return isFunctionKey ? .saved : .refused("Hold ⌃, ⌥ or ⌘ as well, so normal typing still works.")
        }
        if held == .command, !isFunctionKey { return .refused("Apps use ⌘ with one key for their own menus. Hold ⌃ or ⌥ too.") }
        if held.isSubset(of: [.option, .shift]), !isFunctionKey { return .refused("That types a symbol. Hold ⌃ or ⌘ too.") }
        if held.isSubset(of: [.control, .shift]), !isFunctionKey { return .savedWithNote("Terminal uses some ⌃ keys. Pastability now gets this one first.") }
        if held == [.command, .shift] { return .savedWithNote("Some apps use this too. Pastability now gets it first.") }
        return .saved
    }

    static let functionKeys: Set<UInt16> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]

    private static let reserved: [KeyCombo: String] = [
        KeyCombo(12, [.control, .command]): "lock your screen",
        KeyCombo(49, [.control, .command]): "show the emoji picker",
        KeyCombo(3, [.control, .command]): "make a window full screen",
        KeyCombo(2, [.control, .command]): "look up a word",
        KeyCombo(49, .command): "open Spotlight",
        KeyCombo(49, [.option, .command]): "search in Finder",
        KeyCombo(49, .control): "switch keyboards",
        KeyCombo(49, [.control, .option]): "switch keyboards",
        KeyCombo(48, .command): "switch apps",
        KeyCombo(48, [.shift, .command]): "switch apps",
        KeyCombo(53, [.option, .command]): "force an app to quit",
        KeyCombo(2, [.option, .command]): "hide the Dock",
        KeyCombo(12, [.shift, .command]): "log you out",
        KeyCombo(20, [.shift, .command]): "take a screenshot",
        KeyCombo(21, [.shift, .command]): "take a screenshot",
        KeyCombo(23, [.shift, .command]): "take a screenshot",
        KeyCombo(22, [.shift, .command]): "take a screenshot",
        KeyCombo(20, [.control, .shift, .command]): "take a screenshot",
        KeyCombo(21, [.control, .shift, .command]): "take a screenshot",
        KeyCombo(123, .control): "switch desktops", KeyCombo(124, .control): "switch desktops",
        KeyCombo(126, .control): "open Mission Control", KeyCombo(125, .control): "show an app’s windows"
    ]
}
