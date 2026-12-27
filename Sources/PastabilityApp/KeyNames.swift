import AppKit
import Carbon
import PastabilityCore

/// What is printed on the keys of the keyboard in use, in the language it is set to.
enum KeyNames {
    /// Keys whose name doesn't depend on the language.
    private static let fixed: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "esc", 57: "⇪", 71: "⌧", 76: "⌅", 114: "help", 115: "↖", 116: "⇞", 117: "⌦", 119: "↘", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑", 63: "fn", 55: "⌘", 54: "⌘", 56: "⇧", 60: "⇧", 58: "⌥", 61: "⌥", 59: "⌃", 62: "⌃",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        KeyboardPlan.touchID: "Touch ID", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20", 102: "英数", 104: "かな"
    ]
    private static var cache: (layout: String, names: [UInt16: String]) = ("", [:])

    /// For example "V", "Ö" or "↩".
    static func name(of keyCode: UInt16) -> String {
        if let name = fixed[keyCode] { return name }
        let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource().takeRetainedValue()
        let id = TISGetInputSourceProperty(source, kTISPropertyInputSourceID).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } ?? ""
        if cache.layout != id { cache = (id, [:]) }
        if let known = cache.names[keyCode] { return known }
        var name = ""
        if let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) {
            let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
            data.withUnsafeBytes { bytes in
                guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return }
                var dead: UInt32 = 0, length = 0
                var characters = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(
                    layout, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask),
                    &dead, characters.count, &length, &characters
                )
                if status == noErr, length > 0 { name = String(utf16CodeUnits: characters, count: length) }
            }
        }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        // ß has no single capital letter that is printed on keys.
        let printed = name.count == 1 && name.uppercased().count == 1 ? name.uppercased() : name
        cache.names[keyCode] = printed
        return printed
    }

    /// For example "⌃⌘V", or nil when the shortcut is turned off.
    static func label(_ combo: KeyCombo?) -> String? {
        combo.map { $0.modifiers.symbols + name(of: $0.keyCode) }
    }

    /// The same keys for a menu item.
    static func menuKey(_ combo: KeyCombo?) -> (key: String, modifiers: NSEvent.ModifierFlags) {
        guard let combo else { return ("", []) }
        let special: [UInt16: Int] = [
            122: NSF1FunctionKey, 120: NSF2FunctionKey, 99: NSF3FunctionKey, 118: NSF4FunctionKey, 96: NSF5FunctionKey, 97: NSF6FunctionKey, 98: NSF7FunctionKey,
            100: NSF8FunctionKey, 101: NSF9FunctionKey, 109: NSF10FunctionKey, 103: NSF11FunctionKey, 111: NSF12FunctionKey,
            123: NSLeftArrowFunctionKey, 124: NSRightArrowFunctionKey, 125: NSDownArrowFunctionKey, 126: NSUpArrowFunctionKey
        ]
        let key: String
        if let code = special[combo.keyCode].flatMap(UnicodeScalar.init) {
            key = String(Character(code))
        } else {
            switch combo.keyCode {
            case 36: key = "\r"
            case 48: key = "\t"
            case 49: key = " "
            case 51: key = "\u{8}"
            case 53: key = "\u{1b}"
            default: key = name(of: combo.keyCode).lowercased()
            }
        }
        return (key.count == 1 ? key : "", NSEvent.ModifierFlags(combo.modifiers))
    }
}

extension NSEvent.ModifierFlags {
    init(_ modifiers: KeyModifiers) {
        self = []
        if modifiers.contains(.control) { insert(.control) }
        if modifiers.contains(.option) { insert(.option) }
        if modifiers.contains(.shift) { insert(.shift) }
        if modifiers.contains(.command) { insert(.command) }
    }
}

extension KeyModifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.command) { insert(.command) }
    }

    /// The bits Carbon's hotkeys use.
    var carbon: UInt32 {
        var flags = 0
        if contains(.control) { flags |= controlKey }
        if contains(.option) { flags |= optionKey }
        if contains(.shift) { flags |= shiftKey }
        if contains(.command) { flags |= cmdKey }
        return UInt32(flags)
    }
}

extension PastabilityController {
    /// The keys for something, as written in tooltips: "⌃⌘V".
    func keys(for action: ShortcutAction) -> String? {
        if action == .quickPaste, !settings.quickPasteEnabled { return nil }
        return KeyNames.label(settings.shortcuts[action])
    }

    /// "Paste Next (⌃⌘B)", or just the words when there are no keys.
    func tip(_ words: String, _ action: ShortcutAction) -> String { keys(for: action).map { "\(words) (\($0))" } ?? words }

    /// The keys that paste recent clip number 1 to 9.
    func quickKeys(_ number: Int) -> String? {
        guard settings.quickPasteEnabled, let combo = settings.shortcuts[.quickPaste] else { return nil }
        return combo.modifiers.symbols + "\(number)"
    }
}
