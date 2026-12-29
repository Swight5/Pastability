#if DEBUG
import AppKit
import PastabilityCore
import SwiftUI

/// `Pastability --snapshots <folder>` renders every screen with made-up clips.
/// It never touches the real vault or the clipboard.
enum DebugSnapshots {
    static func runIfRequested() -> Bool {
        let arguments = CommandLine.arguments
        if arguments.contains("--check-capture") {
            checkCapture()
            return true
        }
        if let flag = arguments.firstIndex(of: "--demo-vault"), arguments.count > flag + 1 {
            _ = demoController(URL(fileURLWithPath: arguments[flag + 1], isDirectory: true))
            return true
        }
        if arguments.contains("--check-tab") {
            checkTab()
            return true
        }
        if arguments.contains("--check-wall") {
            checkWall()
            return true
        }
        if arguments.contains("--check-personal") {
            checkPersonal()
            return true
        }
        if arguments.contains("--check-typing") {
            checkTyping()
            return true
        }
        if arguments.contains("--check-shelf") {
            checkShelfWindow()
            return true
        }
        guard let flag = arguments.firstIndex(of: "--snapshots"), arguments.count > flag + 1 else {
            // A mistyped check must never fall through and start the app on the real vault.
            guard let unknown = arguments.dropFirst().first(where: { $0.hasPrefix("--") }) else { return false }
            print("Unknown option \(unknown)")
            return true
        }
        let output = URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        NSApp.setActivationPolicy(.accessory)
        if let icon = NSImage(contentsOfFile: "logo-kit/AppIcon.icns") { NSApp.applicationIconImage = icon }
        renderAll(into: output)
        return true
    }

    /// Runs clipboard capture against a private pasteboard and a temporary vault.
    private static func checkCapture() {
        let vault = FileManager.default.temporaryDirectory.appendingPathComponent("pastability-capture-\(UUID().uuidString)")
        let pasteboard = NSPasteboard.withUniqueName()
        defer {
            pasteboard.releaseGlobally()
            try? FileManager.default.removeItem(at: vault)
        }
        let store = LocalVaultStore(baseDirectory: vault, backupDirectory: vault.appendingPathComponent("Backups"))
        let controller = PastabilityController(store: store, pasteboard: pasteboard)
        func copyElsewhere(_ text: String) {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            controller.checkPasteboard()
        }
        func isSaved(_ text: String) -> Bool { controller.items.contains { $0.textContent == text } }
        func check(_ name: String, _ passed: Bool) { print(passed ? "PASS: \(name)" : "FAIL: \(name)") }

        copyElsewhere("first copy")
        check("Saves a copy made in another app", isSaved("first copy"))
        let count = controller.items.count
        if let clip = controller.items.first(where: { $0.textContent == "first copy" }) { controller.copyBackItem(clip) }
        controller.checkPasteboard()
        check("Doesn’t save its own copy again", controller.items.count == count)
        copyElsewhere("copy after copying back")
        check("Saves the next copy after copying a clip back", isSaved("copy after copying back"))
        controller.isPaused = true
        copyElsewhere("copied while paused")
        controller.isPaused = false
        controller.checkPasteboard()
        check("Never saves what was copied while paused", !isSaved("copied while paused"))
        copyElsewhere("copy after resuming")
        check("Saves again after resuming", isSaved("copy after resuming"))

        checkShelf(controller, pasteboard: pasteboard, folder: vault.appendingPathComponent("Files"), check: check, copyElsewhere: copyElsewhere)

        for symbol in Set(SmartActionID.allCases.map(\.symbolName) + ClipKind.allCases.map(\.symbolName) + ProFeature.allCases.map(\.symbolName)) {
            if NSImage(systemSymbolName: symbol, accessibilityDescription: nil) == nil { check("Symbol exists: \(symbol)", false) }
        }
        check("Checked every symbol name", true)
    }

    /// Drives the real shelf window with a made-up pointer: hovering, leaving, clicking away and dragging files to the notch.
    private static func checkShelfWindow() {
        guard CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return print("SKIP: The screen is off, so nothing animates") }
        NSApp.setActivationPolicy(.accessory)
        let vault = FileManager.default.temporaryDirectory.appendingPathComponent("pastability-shelf-\(UUID().uuidString)")
        let drag = NSPasteboard.withUniqueName()
        defer {
            drag.releaseGlobally()
            try? FileManager.default.removeItem(at: vault)
        }
        func check(_ name: String, _ passed: Bool) { print(passed ? "PASS: \(name)" : "FAIL: \(name)") }
        func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

        final class Pointer { var at = NSPoint(x: 200, y: 200); var buttons = 0 }
        let pointer = Pointer()
        let controller = demoController(vault)
        let shelf = NotchShelfController(controller: controller, input: ShelfInput(
            location: { pointer.at }, pressedButtons: { pointer.buttons }, dragPasteboard: drag
        ))
        controller.settings.shelfPlacement = .beside
        controller.settings.islandAutoExpandOnHover = true
        shelf.start()
        wait(0.4)
        guard let panel = shelf.panel, let screen = panel.screen else { return check("The shelf has a window", false) }
        let frame = panel.frame
        let away = NSPoint(x: screen.frame.midX, y: screen.frame.minY + 120)
        func middle(_ rect: NSRect) -> NSPoint { NSPoint(x: rect.midX, y: rect.midY) }

        check("Sits at the very top of the screen", panel.isVisible && frame.maxY == screen.frame.maxY)
        check("Closed, it lets every click through", panel.ignoresMouseEvents && !panel.canBecomeKey)
        pointer.at = middle(shelf.tabFrame); wait(0.09)
        pointer.at = away; wait(0.3)
        check("Passing over it doesn’t open it", !controller.islandIsExpanded)
        pointer.at = middle(shelf.tabFrame); wait(0.6)
        check("Resting on it opens it", controller.islandIsExpanded)
        check("The keyboard stays with the app in use", !panel.isKeyWindow && !NSApp.isActive)
        check("Open, it takes clicks", !panel.ignoresMouseEvents)
        pointer.at = NSPoint(x: shelf.shelfFrame.midX, y: shelf.shelfFrame.minY - 8); wait(0.2)
        check("Clicks just below it reach the app underneath", panel.ignoresMouseEvents)
        check("It stays open near its edge", controller.islandIsExpanded)
        pointer.at = away; wait(0.9)
        check("Leaving closes it", !controller.islandIsExpanded)
        check("Its window never moves", panel.frame == frame)

        pointer.at = middle(shelf.tabFrame); wait(0.6)
        controller.showingQuickNoteComposer = true
        pointer.at = away; wait(0.9)
        shelf.handleOutsideClick()
        check("An unfinished note keeps it open", controller.islandIsExpanded)
        controller.showingQuickNoteComposer = false
        shelf.handleOutsideClick(); wait(0.5)
        check("Clicking elsewhere closes it", !controller.islandIsExpanded)

        checkKeyboard(controller, shelf: shelf, check: check, wait: wait)

        // A drag that carries nothing new must not open it, such as selecting text or moving a window.
        pointer.buttons = 1
        let nearNotch = NSPoint(x: screen.frame.midX, y: screen.frame.maxY - 40)
        pointer.at = nearNotch
        shelf.trackIncomingDrag(); wait(0.2)
        check("Moving a window near the notch doesn’t open it", !controller.islandIsExpanded)
        drag.clearContents()
        drag.writeObjects([URL(fileURLWithPath: "/System/Library/Fonts/Avenir Next.ttc") as NSURL])
        pointer.at = away
        shelf.trackIncomingDrag(); wait(0.1)
        check("Dragging a file elsewhere doesn’t open it", !controller.islandIsExpanded)
        pointer.at = nearNotch
        shelf.trackIncomingDrag(); wait(0.5)
        check("Dragging a file to the notch opens the drop panels", controller.islandIsExpanded && controller.incomingDrag == IncomingDrag(hasFiles: true))
        check("The drop panels can receive the drop", !panel.ignoresMouseEvents)
        pointer.at = away
        shelf.trackIncomingDrag(); wait(0.6)
        check("Dragging away again closes it", !controller.islandIsExpanded && controller.incomingDrag == nil)
        pointer.at = nearNotch
        shelf.trackIncomingDrag(); wait(0.2)
        pointer.buttons = 0
        shelf.finishIncomingDrag(); wait(0.8)
        check("Letting go clears the drop panels", controller.incomingDrag == nil)
        pointer.at = away; wait(0.9)
        check("Then it closes", !controller.islandIsExpanded)

        checkDragging(controller, shelf: shelf, pasteboard: drag, folder: vault.appendingPathComponent("Files"), check: check, wait: wait)

        controller.settings.notchShelfEnabled = false
        shelf.refresh()
        check("Turning the shelf off hides it", !panel.isVisible)
        shelf.stop()
        check("The real clipboard is left alone", !holdsDemoText(.general))
    }

    /// Passes an event through the app's queue, which makes it the current one, as macOS does before it hands a key to a window.
    static func take(_ event: NSEvent) {
        NSApp.postEvent(event, atStart: true)
        // Only this kind of event: a mouse that moves meanwhile would be taken instead, and the key would come a second time.
        _ = NSApp.nextEvent(matching: NSEvent.EventTypeMask(type: event.type), until: .distantPast, inMode: .default, dequeue: true)
    }

    /// True when made-up text from these checks got onto a clipboard.
    static func holdsDemoText(_ pasteboard: NSPasteboard) -> Bool {
        let text = pasteboard.string(forType: .string) ?? ""
        return ["paper-weights", "packaging arrives", "func fold(", "launch note", "Harbour Lane"].contains { text.contains($0) }
    }

    /// Stands in for macOS when something is dropped, so no real drag has to happen.
    private final class FakeDrag: NSObject, NSDraggingInfo {
        let window: NSWindow, point: NSPoint, pasteboard: NSPasteboard
        init(window: NSWindow, point: NSPoint, pasteboard: NSPasteboard) {
            (self.window, self.point, self.pasteboard) = (window, point, pasteboard)
        }
        var draggingDestinationWindow: NSWindow? { window }
        var draggingSourceOperationMask: NSDragOperation { .copy }
        var draggingLocation: NSPoint { point }
        var draggedImageLocation: NSPoint { point }
        var draggedImage: NSImage? { nil }
        var draggingPasteboard: NSPasteboard { pasteboard }
        var draggingSource: Any? { nil }
        var draggingSequenceNumber: Int { 7 }
        var draggingFormation: NSDraggingFormation = .default
        var animatesToDestination = false
        var numberOfValidItemsForDrop = 1
        var springLoadingHighlight: NSSpringLoadingHighlight { .none }
        func slideDraggedImage(to screenPoint: NSPoint) {}
        func resetSpringLoading() {}
        func enumerateDraggingItems(
            options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
            searchOptions: [NSPasteboard.ReadingOptionKey: Any], using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
        ) {}
    }

    /// Presses and drags a real card, and drops onto the real panels. The system drag itself is replaced, so nothing leaves this process.
    private static func checkDragging(
        _ controller: PastabilityController, shelf: NotchShelfController, pasteboard: NSPasteboard, folder: URL,
        check: (String, Bool) -> Void, wait: (Double) -> Void
    ) {
        guard let panel = shelf.panel, let content = panel.contentView else { return }
        let layout = controller.shelfLayout
        /// A point in the window from the shelf's top-left corner.
        func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: layout.shelfX + x, y: panel.frame.height - y) }
        func mouse(_ type: NSEvent.EventType, _ point: NSPoint, clicks: Int = 1) {
            if let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
            ) { panel.sendEvent(event) }
        }
        var handed: [[ClipItem]] = []
        ClipDragger.shared.testHook = { handed.append($0) }
        defer { ClipDragger.shared.testHook = nil }

        controller.islandPinnedOpen = true
        shelf.expand()
        wait(0.6)
        let cards = controller.shelfMatches.map(\.item).filter { !$0.isPinned }
        // The newest clip is in the middle, the next one to its right.
        let stageY = layout.barHeight + 40 + ShelfLayout.stageHeight / 2
        let first = at(layout.shelfWidth / 2, stageY), second = at(layout.shelfWidth / 2 + ShelfLayout.stage.position(at: 1), stageY)
        mouse(.leftMouseDown, first)
        mouse(.leftMouseDragged, NSPoint(x: first.x + 1, y: first.y))
        check("A slight wobble isn’t a drag", handed.isEmpty)
        mouse(.leftMouseDragged, NSPoint(x: first.x + 14, y: first.y - 9))
        mouse(.leftMouseDragged, NSPoint(x: first.x + 30, y: first.y - 30))
        mouse(.leftMouseUp, NSPoint(x: first.x + 30, y: first.y - 30))
        check("Dragging a card picks up that clip, once", handed.map { $0.map(\.id) } == [[cards[0].id]])
        // The stage: clicking brings a card to the middle, and scrolling picks the one that arrives there.
        func scrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView, scroll.contentSize.height > 100 { return scroll }
            return view.subviews.lazy.compactMap(scrollView).first
        }
        let order = controller.shelfMatches.map(\.item), start = order.firstIndex { $0.id == cards[0].id } ?? 0, pitch = ShelfLayout.stage.pitch
        func soon(_ name: String, _ passes: () -> Bool) {
            for _ in 0..<40 where !passes() { wait(0.1) }
            check(name, passes())
        }
        func click(_ point: NSPoint) { mouse(.leftMouseDown, point); mouse(.leftMouseUp, point) }
        if let scroll = scrollView(in: content) {
            func offset() -> CGFloat { scroll.contentView.bounds.minX }
            soon("The newest clip starts in the middle") { abs(offset() - CGFloat(start) * pitch) < 1 }
            click(second); wait(0.1)
            soon("Clicking a small card copies it and brings it to the middle") { controller.selectedItemID == cards[1].id
                && controller.clipboardItemID == cards[1].id && abs(offset() - CGFloat(start + 1) * pitch) < 1 }
            click(at(layout.shelfWidth / 2 + ShelfLayout.stage.position(at: 2), stageY)); wait(0.1)
            soon("So does clicking one farther out") { controller.selectedItemID == cards[3].id && abs(offset() - CGFloat(start + 3) * pitch) < 1 }
            click(at(layout.shelfWidth / 2 - ShelfLayout.stage.position(at: 1), stageY)); wait(0.1)
            soon("And one on the left") { controller.selectedItemID == cards[2].id }
            let driver = StageDriver.inside(scroll.documentView)
            driver?.swipe(by: CGFloat(start + 5) * pitch - 30 - offset())
            soon("Scrolling picks the card that arrives in the middle") { controller.selectedItemID == cards[5].id }
            driver?.letGo()
            soon("Letting go centers the nearest card") { abs(offset() - CGFloat(start + 5) * pitch) < 1 && controller.selectedItemID == cards[5].id }
            scroll.contentView.scroll(to: .zero)
            soon("Nothing but a swipe can move the row") { abs(offset() - CGFloat(start + 5) * pitch) < 1 && controller.selectedItemID == cards[5].id }
            for _ in 0..<5 { withAnimation(Motion.glide) { controller.moveShelf(by: -1) } }
            wait(0.1)
            soon("Wheel clicks and arrows move one card each") { controller.selectedItemID == cards[0].id && abs(offset() - CGFloat(start) * pitch) < 1 }
        } else {
            check("The stage scrolls", false)
        }
        controller.isSelectionMode = true
        controller.selectedIDs = [cards[0].id, cards[1].id]
        wait(0.2)
        mouse(.leftMouseDown, second)
        mouse(.leftMouseDragged, NSPoint(x: second.x + 20, y: second.y - 20))
        mouse(.leftMouseUp, NSPoint(x: second.x + 20, y: second.y - 20))
        check("Dragging a selected card takes the whole selection", handed.last?.map(\.id) == [cards[0].id, cards[1].id])
        controller.clearSelection()

        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = ["a.txt", "b.txt"].map { folder.appendingPathComponent($0) }
        for file in files { try? "test".write(to: file, atomically: true, encoding: .utf8) }
        var targets: [NSView] = []
        func drop(_ objects: [any NSPasteboardWriting], at point: NSPoint, hasFiles: Bool) -> Bool {
            pasteboard.clearContents()
            pasteboard.writeObjects(objects)
            controller.dragPasteboard = pasteboard
            controller.incomingDrag = IncomingDrag(hasFiles: hasFiles)
            wait(0.4)
            // The way macOS looks: the topmost view under the pointer that takes drops.
            func destination(in view: NSView) -> NSView? {
                guard !view.isHidden, view.bounds.contains(view.convert(point, from: nil)) else { return nil }
                for subview in view.subviews.reversed() {
                    if let found = destination(in: subview) { return found }
                }
                return view.registeredDraggedTypes.isEmpty ? nil : view
            }
            guard let target = destination(in: content) else { return false }
            targets.append(target)
            let info = FakeDrag(window: panel, point: point, pasteboard: pasteboard)
            let entered = target.draggingEntered(info)
            wait(0.1)
            let updated = target.draggingUpdated(info)
            guard entered != [] || updated != [], target.prepareForDragOperation(info) else { return false }
            let accepted = target.performDragOperation(info)
            target.concludeDragOperation(info)
            wait(0.2)
            return accepted
        }
        let keep = at(150, 150)
        check("Files dropped on “Keep here” are saved", drop(files.map { $0 as NSURL }, at: keep, hasFiles: true)
            && !(targets.last is ShelfDropView) && files.allSatisfy { file in controller.items.contains { $0.filePaths == [file.path] } })
        check("The drop panels go away", controller.incomingDrag == nil)
        check("Text dropped on the shelf is saved", drop(["dropped on the shelf" as NSString], at: at(350, 150), hasFiles: false)
            && controller.items.contains { $0.textContent == "dropped on the shelf" })
        let gap = folder.appendingPathComponent("gap.txt")
        try? "test".write(to: gap, atomically: true, encoding: .utf8)
        check("A drop beside the panels is kept too", drop([gap as NSURL], at: at(350, 14), hasFiles: true)
            && targets.last is ShelfDropView && controller.items.contains { $0.filePaths == [gap.path] } && controller.incomingDrag == nil)
        let count = controller.items.count
        controller.isDraggingOut = true
        check("A card dropped back on the shelf isn’t saved again", !drop([gap as NSURL], at: at(350, 14), hasFiles: true) && controller.items.count == count)
        controller.isDraggingOut = false
        controller.incomingDrag = nil
        controller.islandPinnedOpen = false
        shelf.collapse()
        wait(0.5)
    }

    /// Sends keys straight to the shelf's window, so nobody's keyboard focus moves.
    private static func checkKeyboard(_ controller: PastabilityController, shelf: NotchShelfController, check: (String, Bool) -> Void, wait: (Double) -> Void) {
        guard let panel = shelf.panel else { return }
        func press(_ characters: String, code: UInt16, flags: NSEvent.ModifierFlags = []) {
            guard let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
            ) else { return }
            take(event)
            if !panel.performKeyEquivalent(with: event) { panel.sendEvent(event) }
            wait(0.12)
        }
        /// Waits for the result, since a busy Mac takes longer to get there.
        func soon(_ name: String, _ passes: () -> Bool) {
            for _ in 0..<30 where !passes() { wait(0.1) }
            check(name, passes())
        }
        shelf.expand()
        controller.islandPinnedOpen = true
        wait(0.5)
        let order = controller.shelfMatches.map(\.item), pinned = order.count(where: \.isPinned)
        func middle() -> ClipItem? { controller.shelfActive(in: controller.shelfMatches)?.item }
        soon("Opens with the newest clip in the middle") { pinned > 0 && middle()?.id == order[pinned].id }
        press("\u{F703}", code: 124, flags: [.numericPad, .function])
        soon("Right arrow moves to the next card") { middle()?.id == order[pinned + 1].id }
        press(" ", code: 49)
        soon("Space opens the card") { controller.shelfPanel == .detail }
        press("\u{1B}", code: 53)
        soon("Esc goes back to the gallery") { controller.shelfPanel == nil && controller.islandIsExpanded }
        press("p", code: 35, flags: .command)
        soon("⌘P pins the card, which moves to the pinned side") { middle()?.id == order[pinned + 1].id && middle()?.isPinned == true
            && controller.shelfMatches.prefix(pinned + 1).allSatisfy(\.item.isPinned) }

        press("g", code: 5, flags: .command)
        soon("⌘G shows every gallery") { controller.shelfShowsGalleries }
        for _ in 0..<2 { press("\u{F703}", code: 124, flags: [.numericPad, .function]) }
        soon("Arrows move along the stacks") { controller.centeredGallery == .kind(.text) }
        press("\r", code: 36)
        soon("Return opens the gallery in the middle") { !controller.shelfShowsGalleries && controller.gallery == .kind(.text)
            && !controller.shelfMatches.isEmpty && controller.shelfMatches.allSatisfy { $0.item.kind == .text } }
        press("\u{1B}", code: 53)
        soon("Esc goes back to all clips") { controller.gallery == .all && controller.islandIsExpanded }
        // Two buttons share the Return key, and each has to answer to its own. A screenshot pastes as a picture, or as the words in it.
        controller.selectedItemID = controller.items.first { $0.kind == .screenshot }?.id
        wait(0.3)
        press("\r", code: 36)
        soon("Return pastes the clip in the middle") { controller.pasteboard.string(forType: .string) == nil && controller.pasteboard.canReadObject(forClasses: [NSImage.self]) }
        press("\r", code: 36, flags: .shift)
        soon("⇧↩ pastes it as plain text") { controller.pasteboard.string(forType: .string) == "Invoice 0042 Harbour Print" }

        press("\u{1B}", code: 53)
        wait(0.6)
        soon("Esc closes the shelf") { !controller.islandIsExpanded && !controller.islandPinnedOpen }
    }

    /// Opens the shelf the way ⌃⌘V does and types. This needs the keyboard for a moment, so it waits until nobody is using the Mac.
    private static func checkTyping() {
        func idle() -> Double { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!) }
        let deadline = Date().addingTimeInterval(45)
        while idle() < 15 {
            guard Date() < deadline else { return print("SKIP: The Mac is in use") }
            Thread.sleep(forTimeInterval: 0.5)
        }
        func check(_ name: String, _ passed: Bool) { print(passed ? "PASS: \(name)" : "FAIL: \(name)") }
        /// Handles events like a running app would, which activation needs.
        func pump(_ seconds: Double) {
            let end = Date().addingTimeInterval(seconds)
            while Date() < end {
                if let event = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.02), inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
            }
        }
        let vault = FileManager.default.temporaryDirectory.appendingPathComponent("pastability-typing-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: vault) }
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let app = NSWorkspace.shared.frontmostApplication, before = app?.processIdentifier
        // macOS brings a program that was just started to the front. The real app has long been in the background by now.
        pump(0.4)
        app?.activate()
        pump(0.4)
        let controller = demoController(vault)
        let shelf = NotchShelfController(controller: controller)
        shelf.start()
        pump(0.2)
        shelf.expand(activateForTyping: true)
        pump(0.6)
        guard let panel = shelf.panel else { return check("The shelf has a window", false) }
        check("Opened by shortcut, it has the keyboard", panel.isKeyWindow)
        check("Search is ready for typing", panel.firstResponder is NSTextView)
        func press(_ characters: String, code: UInt16, flags: NSEvent.ModifierFlags = []) {
            guard let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
            ) else { return }
            take(event)
            NSApp.sendEvent(event)
            pump(0.05)
        }
        for (character, code) in [("p", 35), ("a", 0), ("p", 35), ("e", 14), ("r", 15)] { press(character, code: UInt16(code)) }
        pump(0.15)
        check("Typing searches", controller.searchQuery == "paper" && (1..<10).contains(controller.shelfMatches.count))
        press(" ", code: 49)
        check("Space types a space while searching", controller.searchQuery == "paper " && controller.shelfPanel == nil)
        press("\u{1B}", code: 53)
        check("Esc clears the search", controller.searchQuery.isEmpty && controller.islandIsExpanded)
        controller.selectedItemID = controller.items.first { $0.kind == .screenshot }?.id
        controller.islandPinnedOpen = true
        pump(0.2)
        press("\r", code: 36)
        pump(0.1)
        check("Return pastes from the search field", controller.pasteboard.string(forType: .string) == nil && controller.pasteboard.canReadObject(forClasses: [NSImage.self]))
        press("\r", code: 36, flags: .shift)
        pump(0.1)
        check("⇧↩ pastes plain text from the search field", controller.pasteboard.string(forType: .string) == "Invoice 0042 Harbour Print")
        controller.islandPinnedOpen = false
        press("\u{1B}", code: 53)
        pump(0.5)
        check("Esc again closes the shelf", !controller.islandIsExpanded)
        check("The app you were in has the keyboard again", NSWorkspace.shared.frontmostApplication?.processIdentifier == before && !panel.isKeyWindow)
        shelf.stop()
    }

    /// Dropping in, dragging out, ordering and ZIPs, all in a temporary folder.
    private static func checkShelf(
        _ controller: PastabilityController, pasteboard: NSPasteboard, folder: URL,
        check: (String, Bool) -> Void, copyElsewhere: (String) -> Void
    ) {
        let drag = NSPasteboard.withUniqueName()
        defer { drag.releaseGlobally() }
        func file(_ path: String, _ text: String) -> URL {
            let url = folder.appendingPathComponent(path)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? text.write(to: url, atomically: true, encoding: .utf8)
            return url
        }
        func drop(_ objects: [any NSPasteboardWriting]) -> Bool {
            drag.clearContents()
            drag.writeObjects(objects)
            return controller.acceptDrop(from: drag)
        }
        func run(_ tool: String, _ arguments: [String]) -> String {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.standardOutput = pipe
            try? process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(decoding: data, as: UTF8.self)
        }

        // Order and the clipboard marker
        copyElsewhere("older clip")
        copyElsewhere("newer clip")
        check("The newest clip is in the middle", controller.shelfActive(in: controller.shelfMatches)?.item.textContent == "newer clip")
        check("Marks what is on the clipboard", controller.items.first { $0.id == controller.clipboardItemID }?.textContent == "newer clip")
        let count = controller.items.count
        copyElsewhere("older clip")
        check("Copying something again moves it to the middle", controller.shelfActive(in: controller.shelfMatches)?.item.textContent == "older clip" && controller.items.count == count)
        if let newer = controller.items.first(where: { $0.textContent == "newer clip" }) { controller.togglePin(newer) }
        let pins = controller.shelfMatches.prefix { $0.item.isPinned }.count
        check("Pinned clips wait on the left", pins > 0 && controller.shelfMatches.dropFirst(pins).allSatisfy { !$0.item.isPinned }
            && controller.shelfActive(in: controller.shelfMatches)?.item.textContent == "older clip")
        check("⌃⌘ numbers count from the middle to the right", controller.quickPasteItems.map(\.id) == controller.shelfMatches.dropFirst(pins).prefix(9).map(\.item.id))

        // Galleries
        let galleries = controller.galleries
        let sorted = galleries.filter { if case .kind = $0.id { true } else { false } }
        check("Every clip is in one gallery of its kind", sorted.map(\.count).reduce(0, +) == controller.items.count && galleries.first?.count == controller.items.count)
        check("A gallery’s count matches what it shows", galleries.allSatisfy { gallery in
            controller.gallery = gallery.id
            return controller.gallery == gallery.id && (gallery.id == .snippets ? controller.filteredSnippets.count : controller.shelfMatches.count) == gallery.count
        })
        controller.gallery = .all

        // Dropping in
        let one = file("one.txt", "1"), two = file("two.txt", "2"), three = file("Report [draft].txt", "3")
        check("Accepts one file", drop([one as NSURL]) && controller.items.contains { $0.filePaths == [one.path] })
        check("Accepts several files", drop([two as NSURL, three as NSURL]))
        check("Each file gets its own card", [two, three].allSatisfy { url in controller.items.contains { $0.filePaths == [url.path] } })
        check("Files keep the order they were dropped in", controller.shelfMatches.filter { !$0.item.isPinned }.prefix(2).map(\.item.filePaths) == [[two.path], [three.path]])
        check("Accepts text", drop(["dropped words" as NSString]) && controller.items.contains { $0.textContent == "dropped words" })
        check("Accepts an image", drop([NSImage(data: demoImage())!]) && controller.items.contains { $0.imageFileName != nil })
        drag.clearContents()
        check("Refuses an empty drop", !controller.acceptDrop(from: drag))

        // Dragging out
        let many = ClipItem(kind: .file, title: "3 files", filePaths: [one, two, three].map(\.path))
        check("Drags out every file of a clip", many.dragWriters(store: controller.store).compactMap { ($0 as? NSURL)?.path } == many.filePaths)
        if let image = controller.items.first(where: { $0.imageFileName != nil }), let url = image.dragWriters(store: controller.store).first as? NSURL {
            check("Images drag out as a readable PNG", url.pathExtension == "png" && NSImage(contentsOf: url as URL) != nil && !(url.lastPathComponent ?? "").contains(image.id.uuidString))
        } else {
            check("Images drag out as a readable PNG", false)
        }
        let text = ClipClassifier.classifyText("plain words", sourceAppName: nil, sourceBundleID: nil)
        check("Text drags out as text", text.dragWriters(store: controller.store).first as? NSString == "plain words")

        // ZIPs
        let again = file("elsewhere/one.txt", "another one")
        let archive = PastabilityController.unusedURL(in: folder, name: "3 files", extension: "zip")
        let done = DispatchSemaphore(value: 0)
        let sources = [one, three, again]
        Task.detached {
            _ = await PastabilityController.zip(sources, into: archive)
            done.signal()
        }
        done.wait()
        let names = Set(run("/usr/bin/zipinfo", ["-1", archive.path]).split(separator: "\n").map(String.init))
        check("A ZIP holds every file, even with the same name", names == ["one.txt", "one 2.txt", "Report [draft].txt"])
        check("A new ZIP never replaces an old one", PastabilityController.unusedURL(in: folder, name: "3 files", extension: "zip").lastPathComponent == "3 files 2.zip")

        // Layout
        for beside in [false, true] {
            let layout = NotchShelfController.layout(screenWidth: 1512, screenHeight: 982, notch: 663.5...848.5, barHeight: 32, isBeside: beside)
            let left = 756 - layout.windowSize.width / 2
            check(beside ? "The tab stays clear of the notch" : "The ears wrap the notch",
                  beside ? left + layout.tab.maxX < 663.5 - 40 : left + layout.tab.minX == 663.5 - 38 && left + layout.tab.maxX == 848.5 + 38)
        }
        let small = NotchShelfController.layout(screenWidth: 1024, screenHeight: 640, notch: nil, barHeight: 28, isBeside: false)
        check("Fits a small screen without a notch", small.windowSize.width <= 1024 && small.windowSize.height <= 640 && small.tab.width > 60)
    }

    private static func renderAll(into output: URL) {
        let vault = FileManager.default.temporaryDirectory.appendingPathComponent("pastability-snapshots-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: vault) }

        func shelf(_ name: String, isOpen: Bool = true, _ configure: (PastabilityController) -> Void) {
            let controller = demoController(vault)
            controller.islandIsExpanded = isOpen
            configure(controller)
            let layout = controller.shelfLayout
            let view = ShelfView(controller: controller, onRequestExpand: { _ in }, onRequestCollapse: {})
                .background(alignment: .top) { FakeDesktop(layout: layout) }
            render(view, CGSize(width: layout.windowSize.width, height: controller.islandIsExpanded ? min(controller.shelfOpenHeight + 46, 560) : 120), to: output.appendingPathComponent("shelf-\(name).png"))
        }
        func beside(_ controller: PastabilityController) {
            controller.shelfLayout = NotchShelfController.layout(screenWidth: 1512, screenHeight: 982, notch: 663.5...848.5, barHeight: 32, isBeside: true)
        }
        func studio(_ name: String, width: CGFloat = 1140, _ configure: (PastabilityController) -> Void) {
            let controller = demoController(vault)
            configure(controller)
            render(StudioView(controller: controller, onClose: {}), CGSize(width: width, height: 720), to: output.appendingPathComponent("studio-\(name).png"))
        }
        func settings(_ name: String, _ configure: (PastabilityController) -> Void) {
            let controller = demoController(vault)
            configure(controller)
            render(SettingsPane(tab: controller.settingsTab, controller: controller).background(Color(nsColor: .windowBackgroundColor)), CGSize(width: SettingsTabController.paneSize.width, height: SettingsTabController.paneSize.height), to: output.appendingPathComponent("settings-\(name).png"))
        }

        shelf("clips") { _ in }
        shelf("scrolled") { $0.selectedItemID = $0.shelfMatches[6].item.id }
        shelf("last") { $0.selectedItemID = $0.shelfMatches.last?.item.id }
        shelf("no-pins") { controller in controller.items.indices.forEach { controller.items[$0].isPinned = false } }
        shelf("galleries") { $0.toggleGalleries() }
        shelf("galleries-code") { $0.toggleGalleries(); $0.centeredGallery = .kind(.code) }
        shelf("galleries-new") { $0.toggleGalleries(); $0.centeredGallery = .new }
        shelf("gallery-mine") { $0.gallery = .mine($0.workspaces[1].id) }
        shelf("gallery-empty") { $0.gallery = .mine($0.workspaces[3].id) }
        shelf("pinned") { $0.gallery = .pinned }
        shelf("image") { $0.selectedItemID = $0.items.first { $0.kind == .screenshot }?.id }
        shelf("file") { $0.selectedItemID = $0.items.first { $0.kind == .file }?.id }
        shelf("copied") { controller in controller.copyBackItem(controller.items.first { $0.kind == .link }!) }
        shelf("secret") { $0.searchQuery = "Authorization" }
        shelf("queue") { $0.islandPinnedOpen = true; $0.pasteQueue = Array($0.items.prefix(3).map(\.id)) }
        shelf("select") { $0.isSelectionMode = true; $0.selectedIDs = Set($0.shelfMatches.prefix(3).map(\.item.id)) }
        shelf("snippets") { $0.islandTab = .snippets }
        shelf("empty") { $0.searchQuery = "zzzzqq" }
        shelf("drop") { $0.incomingDrag = IncomingDrag(hasFiles: true) }
        shelf("drop-text") { $0.incomingDrag = IncomingDrag(hasFiles: false) }
        shelf("detail") { $0.shelfDetailOpen = true; $0.selectedItemID = $0.items.first { $0.kind == .code }?.id }
        shelf("detail-pinned") { $0.shelfDetailOpen = true; $0.selectedItemID = $0.items.first(where: \.isPinned)?.id; $0.qrPreviewClipID = $0.selectedItemID }
        shelf("transform") { $0.transformSurface = .island; $0.selectedItemID = $0.items.first { $0.kind == .link }?.id }
        shelf("transform-locked") { $0.previewPlan(.free); $0.transformSurface = .island }
        shelf("new-gallery") { $0.showingNewWorkspaceComposer = true; $0.newWorkspaceSticker = .rocket; $0.newWorkspaceColorHex = "#FF6FA5" }
        shelf("note") { $0.showingQuickNoteComposer = true }
        shelf("snippet") { $0.islandTab = .snippets; $0.showingNewSnippetComposer = true }
        shelf("edit") { $0.beginEditing($0.shelfMatches[0].item) }
        func wall(_ controller: PastabilityController, _ side: ColorWallModel.Side = .wall) {
            controller.gallery = .kind(.color)
            controller.wall.side = side
            for (hex, name, note, source) in [
                ("#0A8F86", "Harbour Teal", "Shop sign", "Safari"), ("#FF6FA5", "Bubblegum", "", "Figma"), ("#F2B632", "Sunday Yellow", "Covers", "Preview"), ("#2473D8", "Copy Blue", "The sheet behind", nil), ("#5B3A8C", "Plum Ink", "", "Mail"), ("#B7D3C6", "Mint Paper", "", nil)
            ] { controller.colors.add(hex: hex, name: name, note: note, origin: source == nil ? .mixed : .screen, sourceAppName: source) }
        }
        shelf("wall") { wall($0) }
        shelf("wall-picked") { wall($0); $0.wall.selected = 1137 }
        shelf("wall-point") { wall($0); $0.wall.point(at: CGPoint(x: 300, y: 130)) }
        shelf("wall-new") { $0.gallery = .kind(.color); $0.wall.side = .wall; $0.settings.colorFormat = .agent; $0.wall.selected = 1137 }
        shelf("wall-between") { wall($0); $0.wall.show(ParsedColor(hex: "#12AB9F")!) }
        shelf("wall-close") { wall($0); $0.wall.resize(CGSize(width: 616, height: 306)); $0.wall.fly(to: 1137) }
        shelf("wall-middle") { wall($0); $0.wall.resize(CGSize(width: 616, height: 306)); $0.wall.zoom(by: 3.6, around: CGPoint(x: 200, y: 90)); $0.wall.selected = 445 }
        shelf("wall-search") { wall($0); $0.searchQuery = "dusty teal" }
        shelf("wall-mine") { wall($0, .mine); $0.wall.selectedPin = $0.colors.pins[2].id }
        shelf("wall-change") { wall($0, .mine); $0.open(ColorDraft(changing: $0.colors.pins[2]), on: .island) }
        shelf("wall-copied") { wall($0, .copied) }
        shelf("wall-mix") { wall($0); $0.wall.selected = 1137; $0.mixColor(on: .island) }
        shelf("closed", isOpen: false) { _ in }
        shelf("closed-news", isOpen: false) { $0.setCompleted("Link saved", symbol: "link") }
        shelf("closed-queue", isOpen: false) { $0.pasteQueue = [$0.items[0].id] }
        shelf("beside", isOpen: false) { beside($0) }
        shelf("beside-news", isOpen: false) { beside($0); $0.setCompleted("Screenshot saved", symbol: "camera.viewfinder") }
        shelf("beside-queue", isOpen: false) { beside($0); $0.pasteQueue = [$0.items[0].id, $0.items[1].id] }
        shelf("beside-paused", isOpen: false) { beside($0); $0.isPaused = true }
        shelf("beside-long", isOpen: false) { beside($0); $0.setCompleted("Added Quarterly report, final version 3.pdf", symbol: "photo.badge.plus") }
        shelf("closed-long", isOpen: false) { $0.setCompleted("Added Quarterly report, final version 3.pdf", symbol: "photo.badge.plus") }
        HoverState.startsOn = true
        shelf("hover") { _ in }
        shelf("drop-hover") { $0.incomingDrag = IncomingDrag(hasFiles: true) }
        HoverState.startsOn = false

        studio("grid") { _ in }
        studio("grid-narrow", width: 860) { $0.inspectorOpen = true }
        studio("carousel") { $0.viewMode = .coverFlow; $0.selectedItemID = $0.items[4].id }
        studio("list") { $0.viewMode = .list }
        studio("inspector") { $0.inspectorOpen = true; $0.selectedItemID = $0.items.first { $0.kind == .code }?.id }
        studio("transform") { $0.transformSurface = .studio; $0.selectedItemID = $0.items.first { $0.kind == .link }?.id }
        studio("snippets") { $0.studioSection = .snippets; $0.showingNewSnippetComposer = true }
        studio("insights") { $0.studioSection = .insights }
        studio("wall") { wall($0); $0.wall.selected = 1137 }
        studio("wall-close") { wall($0); $0.wall.resize(CGSize(width: 840, height: 520)); $0.wall.fly(to: 2461) }
        studio("wall-mine") { wall($0, .mine); $0.wall.selectedPin = $0.colors.pins[0].id }
        studio("wall-mix") { wall($0); $0.wall.selected = 445; $0.mixColor(on: .studio) }
        studio("wall-copied") { wall($0, .copied) }
        studio("new-gallery") { $0.showingNewWorkspaceComposer = true }
        studio("insights-locked") { $0.studioSection = .insights; $0.previewPlan(.free) }

        settings("general") { _ in }
        settings("capture") { $0.settingsTab = .capture }
        settings("privacy") { $0.settingsTab = .privacy }
        settings("plan-unrestricted") { $0.settingsTab = .plan }
        settings("plan-trial") { $0.settingsTab = .plan; $0.previewPlan(.trial(daysLeft: 9)); $0.requestedFeature = .pasteQueue }
        settings("plan-free") { $0.settingsTab = .plan; $0.previewPlan(.free); $0.licenseMessage = "That doesn’t look like a license key. It should start with PSTB1." }
        settings("plan-pro") { $0.settingsTab = .plan; $0.previewPlan(.pro(License(licensee: "Ada Lovelace"))) }
        settings("about") { $0.settingsTab = .about }

        settings("look") { wall($0); $0.settingsTab = .look }
        settings("look-loud") { $0.settingsTab = .look; $0.settings.look = Profile.loudExample.applied(to: $0.settings).look; Theme.shared.wear($0.settings.look) }
        settings("keyboard") { $0.settingsTab = .keyboard }
        for shape in KeyboardInfo.Shape.allCases {
            for hasPad in [false, true] {
                render(
                    KeyboardSpecimen(controller: demoController(vault), keyboard: KeyboardInfo(id: 9, name: "\(shape.title), \(hasPad ? "number pad" : "compact")", shape: shape, hasNumberPad: hasPad)),
                    CGSize(width: 700, height: 330), to: output.appendingPathComponent("keyboard-\(shape.rawValue)\(hasPad ? "-pad" : "").png")
                )
            }
        }
        for step in QuizModel.Step.allCases {
            let controller = demoController(vault)
            let quiz = QuizModel(controller: controller, isFirstRun: step != .result, step: .hello)
            quiz.profile = .loudExample
            quiz.go(to: step)
            render(WelcomeView(controller: controller, quiz: quiz, onFinish: {}), WelcomeView.size, to: output.appendingPathComponent("quiz-\(step.rawValue)-\(step).png"))
        }
        Theme.shared.wear(ShelfLook())
        render(ToastView(message: "Copied to clipboard", symbol: "square.on.square"), CGSize(width: 300, height: 100), to: output.appendingPathComponent("toast.png"))
        render(ButtonSpecimen(), CGSize(width: 520, height: 300), to: output.appendingPathComponent("buttons.png"))
        HoverState.startsOn = true
        render(ButtonSpecimen(), CGSize(width: 520, height: 300), to: output.appendingPathComponent("buttons-hover.png"))
    }

    private static var rendered = 0

    /// `SNAPSHOT_SHARD=0/4` renders every fourth screen, so several processes can share the work.
    private static func isMine() -> Bool {
        defer { rendered += 1 }
        let parts = (ProcessInfo.processInfo.environment["SNAPSHOT_SHARD"] ?? "0/1").split(separator: "/").compactMap { Int($0) }
        return parts.count != 2 || parts[1] < 1 || rendered % parts[1] == parts[0]
    }

    private static func render(_ view: some View, _ size: CGSize, to url: URL) {
        guard isMine() else { return }
        if let filter = ProcessInfo.processInfo.environment["SNAPSHOT_FILTER"], !url.lastPathComponent.contains(filter) { return }
        try? bitmap(of: view, size)?.representation(using: .png, properties: [:])?.write(to: url)
    }

    /// Draws a view in a window far off the screen.
    static func bitmap(of view: some View, _ size: CGSize) -> NSBitmapImageRep? {
        let window = NSWindow(
            contentRect: NSRect(origin: CGPoint(x: -4000, y: -4000), size: size),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        defer { window.close() }
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: ProcessInfo.processInfo.environment["SNAPSHOT_LIGHT"] == nil ? .darkAqua : .aqua)
        window.backgroundColor = NSColor(white: 0.32, alpha: 1)
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height, alignment: .top))
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.7))
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap
    }

    static func demoController(_ vault: URL) -> PastabilityController {
        Theme.shared.wear(ShelfLook())
        try? FileManager.default.removeItem(at: vault)
        let store = LocalVaultStore(baseDirectory: vault, backupDirectory: vault.appendingPathComponent("Backups"))
        let imageID = UUID()
        let imageName = try? store.saveImageData(demoImage(), id: imageID)
        let workspaces = WorkspaceItem.starterWorkspaces
        try? store.saveWorkspaces(workspaces)

        func clip(_ hoursAgo: Double, _ text: String, _ app: String, _ bundle: String?, pinned: Bool = false, uses: Int = 0, tags: [String] = [], workspace: Int? = nil) -> ClipItem {
            var clip = ClipClassifier.classifyText(text, sourceAppName: app, sourceBundleID: bundle)
            clip.createdAt = Date().addingTimeInterval(-hoursAgo * 3600)
            clip.isPinned = pinned
            clip.pasteCount = uses
            clip.tags = tags
            clip.workspaceID = workspace.map { workspaces[$0].id }
            return clip
        }
        var clips = [
            clip(30, "Studio address\n14 Harbour Lane, Unit 3\nRing twice, the bell sticks.", "Notes", "com.apple.Notes", pinned: true, uses: 12, tags: ["address"]),
            clip(0.1, "The new packaging arrives on Thursday. Could you check that the fold lines match the template before we print the full run?", "Mail", "com.apple.mail", workspace: 0),
            clip(0.4, "https://example.com/journal/paper-weights?utm_source=newsletter&utm_medium=email&id=42", "Safari", "com.apple.Safari", uses: 3),
            clip(0.9, "func fold(_ corner: Corner) -> Slip {\n    // Keep it on top\n    let slip = Slip(corner: corner)\n    slip.isPinned = true\n    return slip\n}", "Terminal", "com.apple.Terminal", uses: 5, workspace: 1),
            clip(2, "#E87E24", "Digital Color Meter", "com.apple.DigitalColorMeter", uses: 2, tags: ["brand"], workspace: 2),
            clip(4, "Authorization: Bearer demo_token_0000000000000000", "Terminal", "com.apple.Terminal"),
            clip(26, "Thanks for the quick turnaround. The proofs look great, and the blue sits much better on the uncoated stock.", "Messages", "com.apple.MobileSMS"),
            clip(28, "1766491200", "Terminal", "com.apple.Terminal"),
            clip(75, "{\"size\":\"A5\",\"stock\":\"uncoated\",\"weight\":120}", "Terminal", "com.apple.Terminal", uses: 1, workspace: 1),
            clip(98, "Remember to order more of the 120 gsm paper.", "Notes", "com.apple.Notes")
        ]
        clips.insert(ClipItem(
            id: imageID, createdAt: Date().addingTimeInterval(-1.5 * 3600), kind: .screenshot, title: "Invoice 0042 from Harbour Print",
            ocrText: "Invoice 0042 Harbour Print", imageFileName: imageName, imageWidth: 1280, imageHeight: 720,
            sourceAppName: "Screenshot", contentHash: "demo-image"
        ), at: 4)
        clips.insert(ClipItem(
            createdAt: Date().addingTimeInterval(-3 * 3600), kind: .file, title: "Avenir Next.ttc",
            filePaths: ["/System/Library/Fonts/Avenir Next.ttc"], sourceAppName: "Finder", sourceBundleID: "com.apple.finder"
        ), at: 6)
        for day in 4..<14 {
            for n in 0..<((day * 7) % 5) {
                clips.append(clip(Double(day * 24 + n), "Draft \(day)-\(n) of the launch note", ["Safari", "Mail", "Notes"][n % 3], ["com.apple.Safari", "com.apple.mail", "com.apple.Notes"][n % 3]))
            }
        }
        try? store.saveClips(clips)
        // A clipboard of its own. The real one belongs to whoever is using this Mac.
        let controller = PastabilityController(store: store, pasteboard: .withUniqueName())
        controller.settings.autoPasteOnSelect = false  // Never press ⌘V in whatever app is in front.
        controller.selectedItemID = clips[1].id
        return controller
    }

    private static func demoImage() -> Data {
        let image = NSImage(size: NSSize(width: 640, height: 360), flipped: true) { rect in
            NSColor(white: 0.97, alpha: 1).setFill()
            rect.fill()
            ("Harbour Print" as NSString).draw(at: NSPoint(x: 40, y: 34), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 34)])
            ("Invoice 0042" as NSString).draw(at: NSPoint(x: 40, y: 84), withAttributes: [.font: NSFont.systemFont(ofSize: 22), .foregroundColor: NSColor.darkGray])
            NSColor(white: 0.85, alpha: 1).setFill()
            for row in 0..<4 { NSRect(x: 40, y: 150 + row * 44, width: 560 - row * 60, height: 14).fill() }
            return true
        }
        return NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
    }
}

/// A stand-in for the desktop, menu bar and camera, so the shelf can be judged in place.
private struct FakeDesktop: View {
    let layout: ShelfLayout
    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(hex: 0x7FA6C9), Color(hex: 0xD9C7B4)], startPoint: .top, endPoint: .bottom)
            Rectangle().fill(.white.opacity(0.28)).frame(height: layout.barHeight + 1)
            UnevenRoundedRectangle(bottomLeadingRadius: 9, bottomTrailingRadius: 9).fill(.black).frame(width: 185, height: 32)
        }
    }
}

private extension Profile {
    static var loudExample: Profile {
        var profile = Profile()
        profile.purposes = [.design, .coding, .posting]
        profile.order = Profile.suggestedOrder(for: profile.purposes)
        profile.colors = ["#FF6FA5", "#2EC47A", "#F2B632"]
        profile.energy = .loud
        return profile
    }
}

private struct KeyboardSpecimen: View {
    @StateObject private var recorder: KeyRecorder
    init(controller: PastabilityController, keyboard: KeyboardInfo) {
        let recorder = KeyRecorder(controller: controller)
        recorder.keyboard = keyboard
        _recorder = StateObject(wrappedValue: recorder)
    }
    var body: some View { KeyboardDrawing(recorder: recorder).padding(20) }
}

private struct ButtonSpecimen: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach([SlipTone.ink, .paper], id: \.isPaper) { tone in
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Button { } label: { Label("Paste", systemImage: "arrow.turn.down.left") }.buttonStyle(.slip(.primary))
                        CopyButton(isCopied: false) {}
                        CopyButton(isCopied: true) {}
                        Button("Delete") {}.buttonStyle(.slip(.danger))
                        Button("Disabled") {}.buttonStyle(.slip(.primary)).disabled(true)
                    }
                    HStack(spacing: 10) {
                        Button("Start Using Pastability") {}.buttonStyle(.slip(.primary, size: .large))
                        Button("Small") {}.buttonStyle(.slip(.primary, size: .small))
                        SlipIconButton(symbol: "wand.and.stars", label: "Transform") {}
                        SlipIconButton(symbol: "sidebar.right", label: "Details", isOn: true) {}
                        SlipIconButton(symbol: "trash", label: "Delete", isDanger: true) {}
                    }
                }
                .padding(20)
                .frame(width: 520, height: 150, alignment: .leading)
                .background(tone.surface)
                .environment(\.slipTone, tone)
            }
        }
    }
}
#endif
