import Carbon
import Foundation
import os
import PastabilityCore

/// A press that macOS hands over from any app. The number is 1 to 9 for quick paste, and 0 for everything else.
struct HotkeyPress: Equatable {
    let action: ShortcutAction
    var number = 0

    var id: UInt32 {
        action == .quickPaste ? UInt32(100 + number) : UInt32(ShortcutAction.allCases.firstIndex(of: action)! + 1)
    }

    init(_ action: ShortcutAction, number: Int = 0) {
        self.action = action
        self.number = number
    }

    init?(id: UInt32) {
        if (101...109).contains(id) {
            self.init(.quickPaste, number: Int(id) - 100)
        } else if ShortcutAction.allCases.indices.contains(Int(id) - 1) {
            self.init(ShortcutAction.allCases[Int(id) - 1])
        } else {
            return nil
        }
    }
}

final class GlobalHotkeyManager {
    private static let logger = Logger(subsystem: "com.pastability.app", category: "Hotkeys")
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?
    private let onTrigger: @MainActor (HotkeyPress) -> Void

    init(onTrigger: @escaping @MainActor (HotkeyPress) -> Void) {
        self.onTrigger = onTrigger
    }

    func register(_ shortcuts: ShortcutMap, quickPaste: Bool) {
        unregisterAll()

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else { return noErr }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard err == noErr, let press = HotkeyPress(id: hotKeyID.id) else {
                    return noErr
                }
                let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    manager.onTrigger(press)
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )

        if status != noErr {
            Self.logger.error("Failed to install Carbon event handler: \(status)")
            return
        }

        for action in ShortcutAction.allCases {
            guard let combo = shortcuts[action] else { continue }
            if action != .quickPaste {
                register(combo.keyCode, combo.modifiers, HotkeyPress(action))
            } else if quickPaste {
                for (index, key) in ShortcutMap.digitKeys.enumerated() { register(key, combo.modifiers, HotkeyPress(.quickPaste, number: index + 1)) }
            }
        }
    }

    private func register(_ keyCode: UInt16, _ modifiers: KeyModifiers, _ press: HotkeyPress) {
        let signature: OSType = 0x5053_5442 // 'PSTB'
        let hotKeyID = EventHotKeyID(signature: signature, id: press.id)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(keyCode),
            modifiers.carbon,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            hotKeyRefs.append(ref)
        } else {
            Self.logger.warning("Could not register hotkey \(press.id): status \(status)")
        }
    }

    func unregisterAll() {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }
}
