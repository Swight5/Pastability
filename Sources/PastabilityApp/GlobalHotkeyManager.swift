import Carbon
import Foundation
import os

enum HotkeyAction: Equatable {
    case toggleHistory    // ⌃⌘V
    case captureOCR       // ⌃⌘T
    case toggleNotch      // ⌃⌘N
    case pasteNextQueued  // ⌃⌘B
    case toggleStudio     // ⌃⌘G
    case quickPaste(Int)  // ⌃⌘1 to ⌃⌘9

    var id: UInt32 {
        switch self {
        case .toggleHistory: 1
        case .captureOCR: 2
        case .toggleNotch: 3
        case .pasteNextQueued: 4
        case .toggleStudio: 5
        case .quickPaste(let number): UInt32(10 + number)
        }
    }

    init?(id: UInt32) {
        switch id {
        case 1: self = .toggleHistory
        case 2: self = .captureOCR
        case 3: self = .toggleNotch
        case 4: self = .pasteNextQueued
        case 5: self = .toggleStudio
        case 11...19: self = .quickPaste(Int(id) - 10)
        default: return nil
        }
    }
}

final class GlobalHotkeyManager {
    private static let logger = Logger(subsystem: "com.pastability.app", category: "Hotkeys")
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?
    private let onTrigger: @MainActor (HotkeyAction) -> Void

    init(onTrigger: @escaping @MainActor (HotkeyAction) -> Void) {
        self.onTrigger = onTrigger
    }

    func registerDefaults(quickPaste: Bool) {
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
                guard err == noErr, let action = HotkeyAction(id: hotKeyID.id) else {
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
        register(keyCode: UInt32(kVK_ANSI_G), modifiers: ctrlCmd, action: .toggleStudio)
        if quickPaste {
            let digits = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
            for (index, key) in digits.enumerated() {
                register(keyCode: UInt32(key), modifiers: ctrlCmd, action: .quickPaste(index + 1))
            }
        }
    }

    private func register(keyCode: UInt32, modifiers: UInt32, action: HotkeyAction) {
        let signature: OSType = 0x5053_5442 // 'PSTB'
        let hotKeyID = EventHotKeyID(signature: signature, id: action.id)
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
            Self.logger.warning("Could not register hotkey \(action.id): status \(status)")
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
