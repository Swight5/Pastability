import AppKit
import Carbon
import IOKit
import PastabilityCore

/// A keyboard connected to this Mac, as macOS describes it.
struct KeyboardInfo: Identifiable, Equatable {
    enum Shape: String, CaseIterable, Identifiable {
        case ansi, iso, jis
        var id: String { rawValue }
        var title: String {
            switch self {
            case .ansi: "US shape"
            case .iso: "European shape"
            case .jis: "Japanese shape"
            }
        }
    }

    var id: UInt64
    var name: String
    var isBuiltIn = false
    var shape = Shape.ansi
    var hasNumberPad = false
    /// The number macOS puts on every key press from this keyboard.
    var type = 0

    /// Apple keyboards with a number pad, by product number. Others show their pad once one of its keys is pressed.
    private static let applePads: Set<Int> = [0x0220, 0x0221, 0x0222, 0x024F, 0x0250, 0x0251, 0x026C, 0x029F, 0x0322]

    /// Every connected keyboard, external ones first: whoever plugged one in is most likely typing on it.
    static func connected() -> [KeyboardInfo] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDEventService"), &iterator) == KERN_SUCCESS else { return [current()] }
        defer { IOObjectRelease(iterator) }
        var found: [KeyboardInfo] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            func value<T>(_ key: String) -> T? { IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? T }
            guard value("PrimaryUsagePage") == 1, value("PrimaryUsage") == 6 else { continue }
            var entry: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(service, &entry)
            let isBuiltIn = value("Built-In") ?? false
            let properties: [String: Any] = value("HIDEventServiceProperties") ?? [:]
            let type = properties["HIDSubinterfaceID"] as? Int ?? 0
            let standard: Int? = value("StandardType")
            let isApple = [0x05AC, 0x004C].contains(value("VendorID") ?? 0)
            found.append(KeyboardInfo(
                id: entry,
                name: isBuiltIn ? "Built-in keyboard" : value("Product") ?? "Keyboard",
                isBuiltIn: isBuiltIn,
                shape: standard.map { $0 == 1 ? .iso : ($0 == 2 ? .jis : .ansi) } ?? shape(ofType: type),
                hasNumberPad: isApple && applePads.contains(value("ProductID") ?? 0),
                type: type
            ))
        }
        return found.isEmpty ? [current()] : found.sorted { !$0.isBuiltIn && $1.isBuiltIn }
    }

    /// The keyboard used last, when macOS lists none by name.
    private static func current() -> KeyboardInfo {
        let type = Int(LMGetKbdType())
        return KeyboardInfo(id: 0, name: "Keyboard", shape: shape(ofType: type), type: type)
    }

    static func shape(ofType type: Int) -> Shape {
        switch Int(KBGetLayoutType(Int16(truncatingIfNeeded: type))) {
        case Int(kKeyboardISO): .iso
        case Int(kKeyboardJIS): .jis
        default: .ansi
        }
    }
}

// MARK: - Where the keys are

/// One key on the drawing. Places and sizes are in keys, so 1 is an ordinary letter.
struct KeyCap: Identifiable {
    let code: UInt16
    var frame: CGRect
    /// The tall Return on European and Japanese keyboards has a step in it: how far its lower part starts from the left.
    var step: CGFloat = 0
    /// Keys that hold a shortcut, such as ⌘.
    var modifier: KeyModifiers?
    var id: Int { Int(code) * 100 + Int(frame.minX * 4) }
}

struct KeyboardPlan {
    let size: CGSize
    let caps: [KeyCap]

    /// Keys on the number pad. Pressing one shows that the keyboard has a pad.
    static let padKeys: Set<UInt16> = [65, 67, 69, 71, 75, 76, 78, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 92]
    private static let modifiers: [UInt16: KeyModifiers] = [
        55: .command, 54: .command, 56: .shift, 60: .shift, 58: .option, 61: .option, 59: .control, 62: .control
    ]
    /// Keys that can't be part of a shortcut.
    static let silent: Set<UInt16> = [57, 63, 102, 104, touchID]
    /// Touch ID has no key code. It is only on the drawing.
    static let touchID: UInt16 = 0xFFFF

    static func plan(for keyboard: KeyboardInfo) -> KeyboardPlan {
        var caps: [KeyCap] = []
        func row(_ y: CGFloat, from start: CGFloat = 0, _ keys: [(UInt16, CGFloat)]) {
            var x = start
            for (code, width) in keys {
                caps.append(KeyCap(code: code, frame: CGRect(x: x, y: y, width: width, height: 1), modifier: modifiers[code]))
                x += width
            }
        }
        func ones(_ codes: [UInt16]) -> [(UInt16, CGFloat)] { codes.map { ($0, 1) } }
        let hasPad = keyboard.hasNumberPad
        row(0, [(53, hasPad ? 1.5 : 1.5)] + ones([122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]))

        let digits = ones([18, 19, 20, 21, 23, 22, 26, 28, 25, 29])
        let top = ones([12, 13, 14, 15, 17, 16, 32, 34, 31, 35])
        let home = ones([0, 1, 2, 3, 5, 4, 38, 40, 37])
        let low = ones([6, 7, 8, 9, 11, 45, 46, 43, 47, 44])
        switch keyboard.shape {
        case .ansi:
            row(1, [(50, 1)] + digits + ones([27, 24]) + [(51, 1.5)])
            row(2, [(48, 1.5)] + top + ones([33, 30, 42]))
            row(3, [(57, 1.75)] + home + ones([41, 39]) + [(36, 1.75)])
            row(4, [(56, 2.25)] + low + [(60, 2.25)])
        case .iso:
            row(1, [(10, 1)] + digits + ones([27, 24]) + [(51, 1.5)])
            row(2, [(48, 1.5)] + top + ones([33, 30]))
            row(3, [(57, 1.75)] + home + ones([41, 39, 42]))
            row(4, [(56, 1.25), (50, 1)] + low + [(60, 2.25)])
            caps.append(KeyCap(code: 36, frame: CGRect(x: 13.5, y: 2, width: 1, height: 2), step: 0.25))
        case .jis:
            row(1, [(18, 1.5)] + digits.dropFirst() + ones([27, 24, 93, 51]))
            row(2, [(48, 1.5)] + top + ones([33, 30]))
            row(3, [(59, 1.75)] + home + ones([41, 39, 42]))
            row(4, [(56, 1.75)] + low + [(94, 1), (60, 1.75)])
            caps.append(KeyCap(code: 36, frame: CGRect(x: 13.5, y: 2, width: 1, height: 2), step: 0.25))
        }

        if hasPad {
            if keyboard.shape == .jis {
                row(5, [(57, 1.25), (58, 1.25), (55, 1.5), (102, 1.25), (49, 4), (104, 1.25), (54, 1.5), (61, 1.25), (62, 1.25)])
            } else {
                row(5, [(59, 1.5), (58, 1.25), (55, 1.5), (49, 6), (54, 1.5), (61, 1.25), (62, 1.5)])
            }
            let middle: CGFloat = 14.75, pad: CGFloat = 18
            row(0, from: middle, ones([105, 107, 113]))
            row(1, from: middle, ones([63, 115, 116]))
            row(2, from: middle, ones([117, 119, 121]))
            row(4, from: middle + 1, ones([126]))
            row(5, from: middle, ones([123, 125, 124]))
            row(0, from: pad, ones([106, 64, 79, 80]))
            row(1, from: pad, ones([71, 81, 75, 67]))
            row(2, from: pad, ones([89, 91, 92, 78]))
            row(3, from: pad, ones([86, 87, 88, 69]))
            row(4, from: pad, ones([83, 84, 85]))
            row(5, from: pad, [(82, 2), (65, 1)])
            caps.append(KeyCap(code: 76, frame: CGRect(x: pad + 3, y: 4, width: 1, height: 2)))
            return KeyboardPlan(size: CGSize(width: 22, height: 6), caps: caps)
        }
        if keyboard.shape == .jis {
            row(5, [(57, 1), (58, 1), (55, 1.25), (102, 1.25), (49, 3.5), (104, 1.25), (54, 1.25), (63, 1)])
        } else {
            row(5, [(63, 1), (59, 1), (58, 1), (55, 1.25), (49, 5), (54, 1.25), (61, 1)])
        }
        if keyboard.isBuiltIn { row(0, from: 13.5, ones([touchID])) }
        // The arrows: left and right are half as tall, like up and down.
        for (code, x, y) in [(UInt16(123), 11.5, 5.5), (126, 12.5, 5), (125, 12.5, 5.5), (124, 13.5, 5.5)] {
            caps.append(KeyCap(code: code, frame: CGRect(x: x, y: y, width: 1, height: 0.5)))
        }
        return KeyboardPlan(size: CGSize(width: 14.5, height: 6), caps: caps)
    }
}

// MARK: - Listening

/// Follows the keys as they are pressed and turns them into shortcuts.
final class KeyRecorder: ObservableObject {
    struct Message: Equatable {
        enum Tone { case plain, good, bad }
        var text: String
        var tone: Tone
    }

    @Published var keyboards: [KeyboardInfo] = []
    @Published var keyboard = KeyboardInfo(id: 0, name: "Keyboard")
    @Published private(set) var pressed: Set<UInt16> = []
    @Published private(set) var held: KeyModifiers = []
    /// Modifiers clicked on the drawing. They stay down until a key completes them.
    @Published private(set) var sticky: KeyModifiers = []
    @Published private(set) var recording: ShortcutAction?
    @Published var message: Message?
    /// The action that just got new keys, for a moment.
    @Published private(set) var landed: ShortcutAction?

    private let controller: PastabilityController
    private var monitor: Any?
    private var releases: [UInt16: Task<Void, Never>] = [:]
    private var landing: Task<Void, Never>?

    init(controller: PastabilityController) {
        self.controller = controller
        refreshKeyboards()
    }

    var modifiers: KeyModifiers { held.union(sticky) }

    func refreshKeyboards() {
        keyboards = KeyboardInfo.connected()
        if !keyboards.contains(where: { $0.id == keyboard.id }), let first = keyboards.first { keyboard = first }
    }

    // MARK: Watching keys

    func start() {
        refreshKeyboards()
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            guard let self, self.handle(event) else { return event }
            return nil
        }
    }

    func stop() {
        cancel()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        (pressed, held, sticky) = ([], [], [])
    }

    /// True when the key was meant for the recorder and nobody else should see it.
    private func handle(_ event: NSEvent) -> Bool {
        noteKeyboard(of: event)
        held = KeyModifiers(event.modifierFlags)
        switch event.type {
        case .flagsChanged:
            let caps = KeyboardPlan.silent.contains(event.keyCode)
            if held.isEmpty { pressed = [] }
            if let flag = Self.flag(of: event.keyCode) {
                if held.contains(flag) { pressed.insert(event.keyCode) } else { pressed.remove(event.keyCode) }
            } else if caps {
                flash(event.keyCode)
            }
            return false
        case .keyUp:
            pressed.remove(event.keyCode)
            return recording != nil
        case .keyDown:
            // Some key releases never arrive while ⌘ is held, so every key also lets go by itself.
            flash(event.keyCode)
            guard recording != nil, !event.isARepeat else { return recording != nil }
            press(event.keyCode, with: modifiers)
            return true
        default:
            return false
        }
    }

    private static func flag(of code: UInt16) -> KeyModifiers? {
        switch code {
        case 54, 55: .command
        case 56, 60: .shift
        case 58, 61: .option
        case 59, 62: .control
        default: nil
        }
    }

    private func flash(_ code: UInt16) {
        pressed.insert(code)
        releases[code]?.cancel()
        releases[code] = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            self?.pressed.remove(code)
        }
    }

    /// The drawing changes to the keyboard that was just typed on, and grows a number pad once one is used.
    private func noteKeyboard(of event: NSEvent) {
        if let type = event.cgEvent.map({ Int($0.getIntegerValueField(.keyboardEventKeyboardType)) }), type != 0, type != keyboard.type {
            if let match = keyboards.first(where: { $0.type == type }) {
                keyboard = match
            } else {
                refreshKeyboards()
                if let match = keyboards.first(where: { $0.type == type }) { keyboard = match }
            }
        }
        if event.type == .keyDown, KeyboardPlan.padKeys.contains(event.keyCode), !keyboard.hasNumberPad { keyboard.hasNumberPad = true }
    }

    // MARK: Setting a shortcut

    func record(_ action: ShortcutAction) {
        guard recording != action else { return cancel() }
        recording = action
        sticky = []
        message = Message(text: action == .quickPaste ? "Hold your keys and press any number from 1 to 9." : "Press the new keys, or click them on the drawing.", tone: .plain)
        controller.onPauseShortcuts?(true)
    }

    func cancel() {
        guard recording != nil else { return }
        recording = nil
        sticky = []
        message = nil
        controller.onPauseShortcuts?(false)
    }

    /// A key on the drawing was clicked.
    func click(_ cap: KeyCap) {
        // A key let go in another app never tells this one.
        held = KeyModifiers(NSEvent.modifierFlags)
        if recording == nil {
            // A key that is in use leads to what it does.
            if let action = action(on: cap.code) { record(action) } else { message = Message(text: "Choose something in the list first, then press its new keys.", tone: .plain) }
            return
        }
        if let flag = cap.modifier {
            sticky.formSymmetricDifference(flag)
        } else if !KeyboardPlan.silent.contains(cap.code) {
            flash(cap.code)
            press(cap.code, with: modifiers)
        }
    }

    private func press(_ code: UInt16, with modifiers: KeyModifiers) {
        guard let action = recording, !KeyboardPlan.silent.contains(code) else { return }
        if modifiers.isEmpty {
            if code == 53 { return cancel() }
            if code == 51 || code == 117 { return clear(action) }
        }
        set(KeyCombo(code, modifiers), for: action)
    }

    func clear(_ action: ShortcutAction) {
        set(nil, for: action)
        message = Message(text: "\(action.title): no keys now.", tone: .plain)
    }

    func reset() {
        cancel()
        controller.updateSettings { $0.shortcuts = .standard }
        message = Message(text: "Every shortcut is back to how it came.", tone: .good)
    }

    private func set(_ combo: KeyCombo?, for action: ShortcutAction) {
        var map = controller.settings.shortcuts
        let outcome = map.set(combo, for: action)
        if case .refused(let reason) = outcome {
            sticky = []
            message = Message(text: reason, tone: .bad)
            return
        }
        recording = nil
        sticky = []
        controller.updateSettings {
            $0.shortcuts = map
            if action == .quickPaste, combo != nil { $0.quickPasteEnabled = true }
        }
        controller.onPauseShortcuts?(false)
        land(action)
        let keys = KeyNames.label(map[action]) ?? "Nothing"
        switch outcome {
        case .saved: message = Message(text: "\(keys) it is.", tone: .good)
        case .savedWithNote(let note): message = Message(text: "\(keys) it is. \(note)", tone: .good)
        case .swapped(let other):
            let rest = KeyNames.label(map[other]).map { "now has \($0)" } ?? "has no keys now"
            message = Message(text: "\(keys) it is. “\(other.title)” \(rest).", tone: .good)
        case .refused: break
        }
    }

    private func land(_ action: ShortcutAction) {
        landed = action
        landing?.cancel()
        landing = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1100))
            guard !Task.isCancelled else { return }
            self?.landed = nil
        }
    }

    // MARK: What the drawing shows

    /// What a key does with the modifiers held now, or with any when none are held.
    func action(on code: UInt16) -> ShortcutAction? {
        ShortcutAction.allCases.first { action in
            guard let combo = controller.settings.shortcuts[action], modifiers.isEmpty || combo.modifiers == modifiers else { return false }
            if action == .quickPaste { return controller.settings.quickPasteEnabled && ShortcutMap.digitKeys.contains(code) }
            return combo.keyCode == code
        }
    }

    /// While modifiers are held, keys that macOS or typing needs are struck out.
    func isTaken(_ code: UInt16) -> Bool {
        guard recording != nil, !modifiers.isEmpty, !KeyboardPlan.silent.contains(code) else { return false }
        if case .refused = ShortcutMap.judge(KeyCombo(code, modifiers)) { return true }
        return false
    }
}

extension ShortcutAction {
    var doodle: Doodle {
        switch self {
        case .shelf, .shelfToo: .stack
        case .studio: .eye
        case .screenText: .scissors
        case .pickColor: .dropper
        case .pasteNext: .plane
        case .quickPaste: .bolt
        }
    }

    var ink: UInt32 {
        switch self {
        case .shelf, .shelfToo: 0xF7B267
        case .studio: 0x8FC1FF
        case .screenText: 0xFF9FC2
        case .pickColor: 0xFF9A8C
        case .pasteNext: 0x9BE0B8
        case .quickPaste: 0xFFD95E
        }
    }
}
