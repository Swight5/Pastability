#if DEBUG
import AppKit
import PastabilityCore
import SwiftUI

/// Checks for the parts people shape themselves: the color wall, the shortcuts, the look and the quiz.
/// Everything happens in temporary vaults with clipboards of their own.
extension DebugSnapshots {
    private static func check(_ name: String, _ passed: Bool) { print(passed ? "PASS: \(name)" : "FAIL: \(name)") }

    /// Hands out events the way a running app would.
    private static func pump(_ seconds: Double) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if let event = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.02), inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
        }
    }

    private static func soon(_ name: String, _ passes: () -> Bool) {
        for _ in 0..<30 where !passes() { pump(0.1) }
        check(name, passes())
    }

    private static func vault(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("pastability-\(name)-\(UUID().uuidString)")
    }

    // MARK: The wall

    /// Points, clicks, drags and scrolls on the real wall inside the real shelf.
    static func checkWall() {
        guard CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return print("SKIP: The screen is off, so nothing animates") }
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let folder = vault("wall")
        defer { try? FileManager.default.removeItem(at: folder) }
        let controller = demoController(folder), wall = controller.wall
        let far = NSPoint(x: 200, y: 200)
        let shelf = NotchShelfController(controller: controller, input: ShelfInput(location: { far }, pressedButtons: { 0 }, dragPasteboard: .withUniqueName()))
        shelf.start()
        controller.islandPinnedOpen = true
        shelf.expand()
        controller.gallery = .kind(.color)
        pump(0.9)
        func find(_ view: NSView) -> NSView? {
            if String(describing: type(of: view)).contains("WallTouchView") { return view }
            return view.subviews.lazy.compactMap(find).first
        }
        guard let panel = shelf.panel, var touch = panel.contentView.flatMap(find) else { return check("The Colors gallery opens the wall", false) }
        check("The Colors gallery opens the wall", controller.showsColorWall && abs(touch.bounds.width - wall.viewport.width) < 1)

        func middle(_ number: Int) -> CGPoint {
            let frame = wall.geometry.frame(ColorWallModel.place(of: number))
            return CGPoint(x: frame.midX, y: frame.midY)
        }
        func send(_ type: NSEvent.EventType, _ spot: CGPoint, clicks: Int = 1, delta: CGSize = .zero) {
            let cgType: CGEventType = switch type { case .leftMouseDown: .leftMouseDown; case .leftMouseUp: .leftMouseUp; case .leftMouseDragged: .leftMouseDragged; default: .mouseMoved }
            guard let plain = NSEvent.mouseEvent(
                with: type, location: touch.convert(spot, to: nil), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
            ) else { return }
            var event = plain
            if delta != .zero, let raw = plain.cgEvent?.copy() {
                raw.type = cgType
                raw.setIntegerValueField(.mouseEventDeltaX, value: Int64(delta.width))
                raw.setIntegerValueField(.mouseEventDeltaY, value: Int64(delta.height))
                event = NSEvent(cgEvent: raw) ?? plain
            }
            switch type {
            case .leftMouseDown: touch.mouseDown(with: event)
            case .leftMouseDragged: touch.mouseDragged(with: event)
            case .leftMouseUp: touch.mouseUp(with: event)
            default: touch.mouseMoved(with: event)
            }
        }
        func click(_ number: Int, twice: Bool = false) {
            let spot = middle(number)
            for count in 1...(twice ? 2 : 1) { send(.leftMouseDown, spot, clicks: count); send(.leftMouseUp, spot, clicks: count) }
            pump(0.1)
        }
        func press(_ characters: String, code: UInt16, flags: NSEvent.ModifierFlags = []) {
            guard let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
            ) else { return }
            take(event)
            if !panel.performKeyEquivalent(with: event) { panel.sendEvent(event) }
            pump(0.12)
        }

        send(.mouseMoved, middle(1234))
        check("Pointing names the color underneath", wall.pointed == 1234)
        click(1234)
        soon("Clicking picks it") { wall.selected == 1234 && controller.pickedColor?.serial == "PB-1234" }
        click(2050, twice: true)
        soon("Double-clicking copies its code") { controller.pasteboard.string(forType: .string) == ColorAtlas.color(2050)?.hexString }
        controller.copySerial("PB-2050")
        soon("Its number can be copied too") { controller.pasteboard.string(forType: .string) == "PB-2050" }

        let count = controller.colors.pins.count, number = controller.colors.nextNumber
        wall.isHoldingPin = true
        pump(0.1)
        click(700)
        soon("Dropping a pin opens the color to name it") { wall.draft?.number == number && controller.shelfPanel == .color && !wall.isHoldingPin }
        wall.draft?.name = "Checked"
        wall.draft?.note = "From the check"
        controller.saveDraft()
        soon("Saving keeps it with a serial of its own") { controller.colors.pins.count == count + 1
            && controller.colors.pins.contains { $0.number == number && $0.name == "Checked" && $0.color.hexString == ColorAtlas.color(700)?.hexString } }
        check("It is on disk", LocalVaultStore(baseDirectory: folder, backupDirectory: folder).loadColors().pins.contains { $0.name == "Checked" })
        wall.side = .wall
        pump(0.6)

        // Leaving the wall for your own colors made a new view of it.
        guard let again = panel.contentView.flatMap(find) else { return check("The wall comes back", false) }
        touch = again
        func scroll(_ amount: Int32) {
            guard let raw = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: amount, wheel2: 0, wheel3: 0), let event = NSEvent(cgEvent: raw) else { return }
            touch.scrollWheel(with: event)
        }
        for _ in 0..<12 { scroll(3) }
        soon("The wheel comes closer") { wall.zoom > 3 }
        wall.center(on: CGPoint(x: 0.5, y: 0.5))
        let before = wall.center
        send(.leftMouseDown, CGPoint(x: 300, y: 150))
        for step in 1...6 { send(.leftMouseDragged, CGPoint(x: 300 - step * 12, y: 150), delta: CGSize(width: -12, height: 0)) }
        send(.leftMouseUp, CGPoint(x: 228, y: 150))
        soon("Dragging moves along the wall") { wall.center.x > before.x + 0.002 }
        for _ in 0..<60 { scroll(-6) }
        soon("Scrolling back shows everything again") { wall.zoom == 1 && abs(wall.center.x - 0.5) < 0.001 && abs(wall.center.y - 0.5) < 0.001 }

        wall.selected = 1234
        press("\u{F703}", code: 124, flags: [.numericPad, .function])
        let next = ColorWallModel.place(of: 1234).column + 1
        soon("Arrows step from color to color") { wall.selected.map { ColorWallModel.place(of: $0).column } == next % ColorAtlas.columns }
        press("c", code: 8, flags: .command)
        soon("⌘C copies the picked color") { controller.pasteboard.string(forType: .string) == controller.pickedColor?.color.hexString }
        press("=", code: 24, flags: .command)
        soon("⌘+ comes closer") { wall.zoom > 1.5 }
        press("0", code: 29, flags: .command)
        soon("⌘0 shows the whole wall") { wall.zoom == 1 }
        controller.searchQuery = "PB-0427"
        soon("Searching for a number flies to it") { wall.selected == 427 && wall.zoom > 3 }
        controller.searchQuery = "teal"
        soon("Searching for a name dims the rest") { (wall.matches?.count ?? 0) > 50 }
        press("\u{1B}", code: 53)
        soon("Esc clears the search") { controller.searchQuery.isEmpty && wall.matches == nil }
        press("\u{1B}", code: 53)
        soon("Esc again leaves the wall") { controller.gallery == .all && controller.islandIsExpanded }
        shelf.stop()
        check("The real clipboard is left alone", !holdsDemoText(.general))
    }

    // MARK: Shortcuts, look and quiz

    static func checkPersonal() {
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let folder = vault("personal")
        defer { try? FileManager.default.removeItem(at: folder) }
        let controller = demoController(folder)
        checkRecorder(controller)
        checkLook(controller, folder: folder)
        checkQuiz(controller)
        checkSettingsWindow(controller)
    }

    /// Real key events, taken from the app's own queue, reach the drawing of the keyboard.
    private static func checkRecorder(_ controller: PastabilityController) {
        var pauses: [Bool] = []
        controller.onPauseShortcuts = { pauses.append($0) }
        let recorder = KeyRecorder(controller: controller)
        recorder.start()
        defer { recorder.stop() }
        func press(_ code: UInt16, _ flags: NSEvent.ModifierFlags = [], up: Bool = true) {
            for type in up ? [NSEvent.EventType.keyDown, .keyUp] : [.keyDown] {
                if let event = NSEvent.keyEvent(
                    with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: 0, context: nil, characters: "x", charactersIgnoringModifiers: "x", isARepeat: false, keyCode: code
                ) { NSApp.postEvent(event, atStart: false) }
            }
            pump(0.08)
        }
        func keys(_ action: ShortcutAction) -> KeyCombo? { controller.settings.shortcuts[action] }

        check("Finds the keyboard: \(recorder.keyboard.name), \(recorder.keyboard.shape.title)", !recorder.keyboards.isEmpty && !recorder.keyboard.name.isEmpty)
        press(0, up: false)
        check("A key goes down on the drawing", recorder.pressed.contains(0))
        soon("And comes up again by itself") { !recorder.pressed.contains(0) }

        recorder.record(.studio)
        check("Old shortcuts rest while new keys are chosen", pauses == [true])
        press(38, [.option, .command])
        check("Pressing keys sets them", keys(.studio) == KeyCombo(38, [.option, .command]) && recorder.recording == nil && recorder.landed == .studio)
        check("Then shortcuts work again", pauses == [true, false])

        recorder.record(.studio)
        press(8, .command)
        check("⌘C stays with the apps", keys(.studio) == KeyCombo(38, [.option, .command]) && recorder.recording == .studio && recorder.message?.tone == .bad)
        press(38)
        check("A single letter can’t be a shortcut", recorder.recording == .studio && recorder.message?.tone == .bad)
        press(53)
        check("Esc keeps the old keys", keys(.studio) == KeyCombo(38, [.option, .command]) && recorder.recording == nil)

        let shelf = keys(.shelf), text = keys(.screenText)
        recorder.record(.screenText)
        press(9, [.control, .command])
        check("Keys that were taken trade places", keys(.screenText) == shelf && keys(.shelf) == text)

        recorder.record(.quickPaste)
        press(21, [.control, .option])
        check("One number sets all nine", keys(.quickPaste)?.modifiers == [.control, .option] && controller.quickKeys(7) == "⌃⌥7")

        let caps = KeyboardPlan.plan(for: recorder.keyboard).caps
        func cap(_ code: UInt16) -> KeyCap { caps.first { $0.code == code }! }
        recorder.record(.pasteNext)
        for code: UInt16 in [59, 55, 40] { recorder.click(cap(code)) }
        check("The drawing can be clicked instead", keys(.pasteNext) == KeyCombo(40, [.control, .command]))
        recorder.click(cap(40))
        check("Clicking a key in use changes what it does", recorder.recording == .pasteNext)
        press(51)
        check("⌫ takes the keys away", keys(.pasteNext) == nil && controller.keys(for: .pasteNext) == nil)
        press(83, up: false)
        check("A number pad appears once it is used", recorder.keyboard.hasNumberPad)
        recorder.reset()
        check("Reset brings the usual keys back", controller.settings.shortcuts == .standard)
        controller.onPauseShortcuts = nil

        for shape in KeyboardInfo.Shape.allCases {
            for pad in [false, true] {
                let plan = KeyboardPlan.plan(for: KeyboardInfo(id: 1, name: "", shape: shape, hasNumberPad: pad))
                let frames = plan.caps.map { $0.step > 0 ? $0.frame.insetBy(dx: $0.step, dy: 0) : $0.frame }
                let overlaps = frames.indices.contains { a in frames.indices.contains { b in a < b && frames[a].insetBy(dx: 0.02, dy: 0.02).intersects(frames[b].insetBy(dx: 0.02, dy: 0.02)) } }
                let isInside = frames.allSatisfy { CGRect(origin: .zero, size: plan.size).insetBy(dx: -0.01, dy: -0.01).contains($0) }
                check("No keys overlap: \(shape.title)\(pad ? " with number pad" : "")", !overlaps && isInside && Set(plan.caps.map(\.id)).count == plan.caps.count)
            }
        }
    }

    private static func checkLook(_ controller: PastabilityController, folder: URL) {
        var changes = 0
        controller.onSettingsChanged = { changes += 1 }
        defer { controller.onSettingsChanged = nil }
        for width in stride(from: 160.0, through: 230, by: 2) { controller.changeLook { $0.cardWidth = width } }
        check("A slider changes the shelf as it moves", ShelfCard.size.width == 230 && changes >= 30)
        let store = LocalVaultStore(baseDirectory: folder, backupDirectory: folder)
        soon("And is saved when it rests") { store.loadSettings().look.cardWidth == 230 }
        controller.changeLook { $0.shelfWidth = 9999; $0.dots = -4 }
        check("No value can break the shelf", controller.settings.look.shelfWidth == 1000 && controller.settings.look.dots == 0)
        controller.changeLook { $0.hiddenGalleries = ["all", "link"]; $0.galleryOrder = ["code"] }
        check("Hidden galleries leave the shelf, All never does", controller.galleries.contains { $0.id == .all } && !controller.galleries.contains { $0.id == .kind(.link) })
        check("Your order comes first", controller.galleries.first?.id == .kind(.code))
        if let preset = LookPreset.all.first(where: { $0.name == "Bubblegum" }) {
            controller.changeLook { $0 = $0.wearing(preset) }
            check("An ink set recolors everything", Theme.shared.look.accentHex == preset.accent && controller.settings.look.galleryOrder == ["code"])
        }
        controller.changeLook { $0 = ShelfLook() }
        pump(0.5)
    }

    private static func checkQuiz(_ controller: PastabilityController) {
        let settings = controller.settings, workspaces = controller.workspaces
        let quiz = QuizModel(controller: controller, isFirstRun: false)
        quiz.next()
        quiz.toggle(.design); quiz.toggle(.coding); quiz.toggle(.fun); quiz.toggle(.fun)
        check("Answers can be taken back", quiz.profile.purposes == [.design, .coding])
        quiz.next()
        check("The order starts from the answers", quiz.profile.order == Profile.suggestedOrder(for: [.design, .coding]))
        quiz.move(.link, to: 0)
        quiz.next()
        for hex in ["#FF6FA5", "#2EC47A", "#F2B632", "#8A63D2"] { quiz.toggle(color: hex) }
        check("Three colors at most", quiz.profile.colors == ["#FF6FA5", "#2EC47A", "#8A63D2"])
        check("The window wears them at once", Theme.shared.look.accentHex == "#FF6FA5")
        check("Nothing is saved before the end", controller.settings == settings && controller.workspaces == workspaces)
        quiz.close()
        check("Leaving early puts the old colors back", Theme.shared.look == settings.look)
        quiz.next(); quiz.profile.energy = .loud
        quiz.next(); quiz.profile.opening = .keys
        quiz.next()
        let look = controller.settings.look
        check("The shelf takes on the colors", (look.accentHex, look.copyHex, look.dashHex) == ("#FF6FA5", "#2EC47A", "#8A63D2"))
        check("And the order", controller.galleries.prefix(2).map(\.id) == [.all, .kind(.link)])
        check("And how it opens", !controller.settings.islandAutoExpandOnHover)
        check("Galleries with clips in them stay", Set(controller.items.compactMap(\.workspaceID)).isSubset(of: Set(controller.workspaces.map(\.id))))
        check("It won’t ask again", controller.settings.hasSeenQuiz)
        quiz.putBack()
        check("Everything can be put back", controller.settings.look == settings.look && controller.workspaces == workspaces && controller.settings.hasSeenQuiz)
    }

    /// Every tab opens in the real window at the size it was drawn for.
    private static func checkSettingsWindow(_ controller: PastabilityController) {
        let tabs = SettingsTabController(controller: controller), window = NSWindow(contentViewController: tabs)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.orderFrontRegardless()
        for tab in SettingsTab.allCases {
            controller.settingsTab = tab
            tabs.showCurrentTab()
            pump(0.15)
            check("Settings opens \(tab.title)", window.title == tab.title && tabs.view.bounds.width >= SettingsTabController.paneSize.width)
        }
        window.close()
        check("The real clipboard is left alone", !holdsDemoText(.general))
    }
}
#endif
