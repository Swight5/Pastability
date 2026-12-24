import Carbon
import Foundation
import os

enum HotkeyAction: UInt32 {
    case toggleHistory = 1    // ⌃⌘V
    case captureOCR = 2       // ⌃⌘T
    case toggleNotch = 3      // ⌃⌘N
    case pasteNextQueued = 4  // ⌃⌘B
}

final class GlobalHotkeyManager {
    private static let logger = Logger(subsystem: "com.pastability.app", category: "Hotkeys")
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?
    private let onTrigger: @MainActor (HotkeyAction) -> Void

    init(onTrigger: @escaping @MainActor (HotkeyAction) -> Void) {
        self.onTrigger = onTrigger
    }

    func registerDefaults() {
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
                guard err == noErr, let action = HotkeyAction(rawValue: hotKeyID.id) else {
                    return noErr
                }
                let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    manager.onTrigger(action)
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

        let ctrlCmd = UInt32(controlKey | cmdKey)
        register(keyCode: UInt32(kVK_ANSI_V), modifiers: ctrlCmd, action: .toggleHistory)
        register(keyCode: UInt32(kVK_ANSI_T), modifiers: ctrlCmd, action: .captureOCR)
        register(keyCode: UInt32(kVK_ANSI_N), modifiers: ctrlCmd, action: .toggleNotch)
        register(keyCode: UInt32(kVK_ANSI_B), modifiers: ctrlCmd, action: .pasteNextQueued)
    }

    private func register(keyCode: UInt32, modifiers: UInt32, action: HotkeyAction) {
        let signature: OSType = 0x5053_5442 // 'PSTB'
        let hotKeyID = EventHotKeyID(signature: signature, id: action.rawValue)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            hotKeyRefs.append(ref)
        } else {
            Self.logger.warning("Could not register hotkey \(action.rawValue): status \(status)")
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
