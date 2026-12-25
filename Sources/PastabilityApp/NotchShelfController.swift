import AppKit
import PastabilityCore
import SwiftUI

final class ShelfPanelWindow: NSPanel {
    var acceptsKeyboard = false
    override var canBecomeKey: Bool { acceptsKeyboard }
    override var canBecomeMain: Bool { false }
    /// macOS would otherwise push the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Catches drops that miss the three panels, such as in the gap between them, and keeps what was dropped.
/// It is registered from the start, so macOS already knows the shelf takes drops when a drag begins.
final class ShelfDropView: NSView {
    private let controller: PastabilityController

    init(controller: PastabilityController, content: NSView, frame: NSRect) {
        self.controller = controller
        super.init(frame: frame)
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        registerForDraggedTypes([.fileURL, .URL, .string, .png, .tiff])
    }
    required init?(coder: NSCoder) { nil }

    private var accepts: Bool { controller.islandIsExpanded && !controller.isDraggingOut }
    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { accepts ? .copy : [] }
    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { accepts ? .copy : [] }
    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard accepts else { return false }
        controller.incomingDrag = nil
        return controller.acceptDrop(from: sender.draggingPasteboard)
    }
}

/// Where the shelf reads the pointer from. Tests supply their own, so they never move the real one.
struct ShelfInput {
    var location: () -> NSPoint = { NSEvent.mouseLocation }
    var pressedButtons: () -> Int = { NSEvent.pressedMouseButtons }
    var dragPasteboard = NSPasteboard(name: .drag)
}

/// Owns the shelf's window at the top of the screen.
///
/// The window is always as large as the open shelf and never moves. Opening and closing only change the shape
/// drawn inside it, and the window ignores the mouse wherever that shape isn't.
final class NotchShelfController {
    private let controller: PastabilityController
    private(set) var panel: ShelfPanelWindow?
    private var pollTimer: Timer?
    private var monitors: [Any] = []
    private var observers: [(NotificationCenter, any NSObjectProtocol)] = []

    private var openedPassively = false
    private var pointerRestingSince: Date?
    private var collapseDeadline: Date?
    private var dropBaseline = 0
    private var dragContents: IncomingDrag?
    private var wheelTarget: CGFloat?

    /// Apps that also live in the notch. While one runs, Pastability sits beside the notch by default.
    private static let notchAppIDs: Set<String> = ["com.ebullioscopic.atoll", "theboringteam.boringnotch", "lo.cafe.notchnook", "com.henrikruscon.alcove"]
    private static let notchAppNames: Set<String> = ["atoll", "boring notch", "boringnotch", "notchnook", "alcove", "dynamiclake", "snapaste"]

    private let input: ShelfInput

    init(controller: PastabilityController, input: ShelfInput = ShelfInput()) {
        self.controller = controller
        self.input = input
    }

    // MARK: Lifecycle

    func start() {
        stop()
        mountPanelIfNeeded()
        dropBaseline = input.dragPasteboard.changeCount

        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer

        addMonitor(global: [.leftMouseDown, .rightMouseDown]) { shelf in
            shelf.dropBaseline = shelf.input.dragPasteboard.changeCount
            shelf.handleOutsideClick()
        }
        addMonitor(global: [.mouseMoved]) { $0.updateMousePassThrough() }
        addMonitor(global: [.leftMouseDragged]) { $0.trackIncomingDrag() }
        addMonitor(global: [.leftMouseUp]) { $0.finishIncomingDrag() }
        let wheel = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.scrollSideways(event) == true ? nil : event
        }
        if let wheel { monitors.append(wheel) }

        observe(.default, NSApplication.didChangeScreenParametersNotification)
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didLaunchApplicationNotification)
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didTerminateApplicationNotification)
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        observers.forEach { $0.removeObserver($1) }
        observers = []
        collapseDeadline = nil
        panel?.close()
        panel = nil
        controller.islandIsExpanded = false
    }

    /// Applies a changed setting, screen or neighbor.
    func refresh() {
        guard controller.settings.notchShelfEnabled else {
            collapse()
            panel?.orderOut(nil)
            return
        }
        mountPanelIfNeeded()
        guard let panel, let screen = targetScreen() else { return }
        let layout = Self.layout(on: screen, isBeside: sitsBeside)
        if controller.shelfLayout != layout { controller.shelfLayout = layout }
        let frame = windowFrame(on: screen, layout: layout)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        panel.level = level(isOpen: controller.islandIsExpanded)
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private func addMonitor(global mask: NSEvent.EventTypeMask, _ action: @escaping @MainActor (NotchShelfController) -> Void) {
        let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
            Task { @MainActor in
                if let self { action(self) }
            }
        }
        if let monitor { monitors.append(monitor) }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        observers.append((center, observer))
    }

    // MARK: Opening and closing

    func togglePinnedOpen() {
        if controller.islandIsExpanded {
            controller.islandPinnedOpen = false
            collapse()
        } else {
            expand(activateForTyping: true)
        }
    }

    /// `activateForTyping` also moves the keyboard here. Without it, the app you are in keeps it.
    func expand(activateForTyping wantsKeyboard: Bool = false) {
        var activateForTyping = wantsKeyboard
        #if DEBUG
        if ProcessInfo.processInfo.environment["PASTABILITY_QUIET"] != nil { activateForTyping = false }
        #endif
        collapseDeadline = nil
        refresh()
        guard let panel, controller.settings.notchShelfEnabled else { return }
        controller.rememberFrontmostAppIfExternal()
        // Start at the newest clip each time, with its card ready to paste.
        if !controller.islandIsExpanded { controller.selectedItemID = nil }
        if !controller.islandIsExpanded || activateForTyping { openedPassively = !activateForTyping }

        panel.acceptsKeyboard = true
        panel.level = level(isOpen: true)
        if activateForTyping {
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.orderFrontRegardless()
        }
        if activateForTyping { controller.shelfTypingRequest = (controller.shelfTypingRequest ?? 0) + 1 }
        controller.islandIsExpanded = true
        updateMousePassThrough()
    }

    func collapse() {
        collapseDeadline = nil
        pointerRestingSince = nil
        guard let panel, controller.islandIsExpanded else { return }
        let hadKeyboard = panel.isKeyWindow

        controller.islandIsExpanded = false
        controller.transformSurface = nil
        controller.isEditingSelectedClip = false
        controller.qrPreviewClipID = nil
        controller.shelfDetailOpen = false
        controller.showingNewSnippetComposer = false
        controller.showingNewWorkspaceComposer = false
        controller.showingQuickNoteComposer = false
        controller.incomingDrag = nil
        controller.shelfTypingRequest = nil

        openedPassively = false
        panel.ignoresMouseEvents = true
        panel.acceptsKeyboard = false
        if hadKeyboard { controller.returnFocus() }
        Task { @MainActor in
            // Once the closing animation is over, step back behind the other notch app.
            try? await Task.sleep(for: .milliseconds(420))
            guard !controller.islandIsExpanded else { return }
            panel.level = level(isOpen: false)
            if panel.isKeyWindow {
                panel.orderOut(nil)
                panel.orderFrontRegardless()
            }
        }
    }

    private func mountPanelIfNeeded() {
        guard controller.settings.notchShelfEnabled, panel == nil, let screen = targetScreen() else { return }
        let layout = Self.layout(on: screen, isBeside: sitsBeside)
        controller.shelfLayout = layout

        let window = ShelfPanelWindow(
            contentRect: windowFrame(on: screen, layout: layout),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = level(isOpen: false)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.title = "Pastability Shelf"
        let host = NSHostingView(
            rootView: ShelfView(
                controller: controller,
                onRequestExpand: { [weak self] activate in self?.expand(activateForTyping: activate) },
                onRequestCollapse: { [weak self] in
                    self?.controller.islandPinnedOpen = false
                    self?.collapse()
                }
            )
        )
        host.safeAreaRegions = []  // The view draws around the camera itself.
        host.sizingOptions = []
        window.contentView = ShelfDropView(controller: controller, content: host, frame: NSRect(origin: .zero, size: window.frame.size))
        window.orderFrontRegardless()
        panel = window
    }

    // MARK: Pointer

    /// Work in progress that a stray pointer or click should never close.
    private var isBusy: Bool {
        controller.islandPinnedOpen || (controller.shelfPanel != nil && controller.shelfPanel != .detail)
    }

    private func poll() {
        guard controller.settings.notchShelfEnabled, panel != nil else { return }
        updateMousePassThrough()
        let mouse = input.location()

        guard controller.islandIsExpanded else {
            guard controller.settings.islandAutoExpandOnHover, input.pressedButtons() == 0,
                  tabFrame.insetBy(dx: -2, dy: -2).contains(mouse) else {
                pointerRestingSince = nil
                return
            }
            // A short rest, so passing through on the way to a menu doesn't open it.
            if let since = pointerRestingSince {
                if Date().timeIntervalSince(since) >= 0.12 { expand() }
            } else {
                pointerRestingSince = Date()
            }
            return
        }

        // Only a shelf that opened by itself closes by itself.
        guard openedPassively, !isBusy, controller.incomingDrag == nil, input.pressedButtons() == 0 || controller.isDraggingOut,
              !shelfFrame.insetBy(dx: -22, dy: -22).contains(mouse) else {
            collapseDeadline = nil
            return
        }
        if let deadline = collapseDeadline {
            if Date() >= deadline { collapse() }
        } else {
            collapseDeadline = Date().addingTimeInterval(0.35)
        }
    }

    /// Clicks reach the apps underneath everywhere except on the shelf itself.
    private func updateMousePassThrough() {
        guard let panel else { return }
        let ignores = !controller.islandIsExpanded || !shelfFrame.contains(input.location())
        if panel.ignoresMouseEvents != ignores { panel.ignoresMouseEvents = ignores }
    }

    func handleOutsideClick() {
        guard controller.islandIsExpanded, !isBusy, !shelfFrame.contains(input.location()) else {
            // With hovering turned off, a click on the tab opens the shelf.
            if !controller.islandIsExpanded, !controller.settings.islandAutoExpandOnHover, tabFrame.contains(input.location()) {
                expand(activateForTyping: true)
            }
            return
        }
        collapse()
    }

    /// The gallery runs sideways, so an ordinary up-and-down wheel or swipe moves it too.
    private func scrollSideways(_ event: NSEvent) -> Bool {
        guard let panel, event.window === panel, abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX),
              let content = panel.contentView,
              let scroll = content.hitTest(content.convert(event.locationInWindow, from: nil))?.enclosingScrollView,
              let document = scroll.documentView,
              document.frame.width > scroll.contentSize.width + 1, document.frame.height <= scroll.contentSize.height + 1
        else { return false }

        let clip = scroll.contentView
        let limit = document.frame.width - scroll.contentSize.width
        if event.hasPreciseScrollingDeltas {
            clip.scroll(to: NSPoint(x: min(max(clip.bounds.minX - event.scrollingDeltaY, 0), limit), y: clip.bounds.minY))
            scroll.reflectScrolledClipView(clip)
        } else {
            // A clicky wheel moves in steps; glide between them.
            let from = wheelTarget ?? clip.bounds.minX
            let target = min(max(from - event.scrollingDeltaY * 46, 0), limit)
            wheelTarget = target
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.26
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                clip.animator().setBoundsOrigin(NSPoint(x: target, y: clip.bounds.minY))
            }, completionHandler: { [weak self] in
                Task { @MainActor in
                    if self?.wheelTarget == target { self?.wheelTarget = nil }
                    scroll.reflectScrolledClipView(clip)
                }
            })
        }
        return true
    }

    // MARK: Files dragged toward the notch

    func trackIncomingDrag() {
        guard controller.settings.notchShelfEnabled, !controller.isDraggingOut else { return }
        let mouse = input.location()
        guard let screen = targetScreen(), mouse.y > screen.frame.maxY - ShelfLayout.tallHeight - 60 else {
            leaveIncomingDrag()
            return
        }
        if dragContents == nil {
            let pasteboard = input.dragPasteboard
            guard pasteboard.changeCount != dropBaseline else { return }
            let types = Set(pasteboard.types ?? [])
            if types.contains(.fileURL) {
                dragContents = IncomingDrag(hasFiles: true)
            } else if !types.isDisjoint(with: [.string, .URL, .png, .tiff]) {
                dragContents = IncomingDrag(hasFiles: false)
            }
        }
        guard let dragContents else { return }

        if controller.islandIsExpanded {
            if shelfFrame.insetBy(dx: -12, dy: -12).contains(mouse) {
                if controller.incomingDrag != dragContents { controller.incomingDrag = dragContents }
                updateMousePassThrough()
            } else {
                leaveIncomingDrag()
            }
        } else {
            // Files get a wide landing strip around the notch. Text has to be brought right to it.
            let strip = dragContents.hasFiles
                ? NSRect(x: screen.frame.midX - 210, y: screen.frame.maxY - 80, width: 420, height: 90)
                : tabFrame.insetBy(dx: -10, dy: -10)
            if strip.contains(mouse) || tabFrame.insetBy(dx: -10, dy: -10).contains(mouse) {
                controller.incomingDrag = dragContents
                expand()
            }
        }
    }

    private func leaveIncomingDrag() {
        if controller.incomingDrag != nil { controller.incomingDrag = nil }
        if openedPassively, !isBusy, controller.islandIsExpanded, dragContents != nil,
           !shelfFrame.insetBy(dx: -60, dy: -60).contains(input.location()) { collapse() }
    }

    func finishIncomingDrag() {
        dragContents = nil
        dropBaseline = input.dragPasteboard.changeCount
        guard controller.incomingDrag != nil else { return }
        Task { @MainActor in
            // The drop itself arrives just after the button is released.
            try? await Task.sleep(for: .milliseconds(500))
            if dragContents == nil { controller.incomingDrag = nil }
        }
    }

    // MARK: Geometry

    private func level(isOpen: Bool) -> NSWindow.Level {
        let base = Int(CGWindowLevelForKey(.statusWindow))
        // Closed, stay below the other notch app so its own panel can cover the tab. Open, stay above it.
        return NSWindow.Level(rawValue: base + (isOpen ? 3 : (sitsBeside ? 1 : 2)))
    }

    private var sitsBeside: Bool {
        switch controller.settings.shelfPlacement {
        case .notch: return false
        case .beside: return true
        case .automatic:
            return NSWorkspace.shared.runningApplications.contains { app in
                Self.notchAppIDs.contains(app.bundleIdentifier?.lowercased() ?? "")
                    || Self.notchAppNames.contains(app.localizedName?.lowercased() ?? "")
            }
        }
    }

    private func targetScreen() -> NSScreen? {
        NSScreen.screens.first { $0.auxiliaryTopLeftArea != nil } ?? NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.main
    }

    static func layout(on screen: NSScreen, isBeside: Bool) -> ShelfLayout {
        var notch: ClosedRange<CGFloat>?
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea, right.minX > left.maxX {
            notch = (left.maxX - screen.frame.minX)...(right.minX - screen.frame.minX)
        }
        let bar = max(screen.safeAreaInsets.top, 28)
        return layout(screenWidth: screen.frame.width, screenHeight: screen.frame.height, notch: notch, barHeight: bar, isBeside: isBeside)
    }

    static func layout(screenWidth: CGFloat, screenHeight: CGFloat, notch: ClosedRange<CGFloat>?, barHeight: CGFloat, isBeside: Bool) -> ShelfLayout {
        let margin: CGFloat = 40
        let width = min(780, screenWidth - 2 * margin)
        let center = notch.map { ($0.lowerBound + $0.upperBound) / 2 } ?? screenWidth / 2
        let windowWidth = width + 2 * margin
        let windowX = center - windowWidth / 2
        let notchWidth = notch.map { $0.upperBound - $0.lowerBound } ?? 0
        let ear = ShelfLayout.ear

        let tab: CGRect
        if isBeside {
            // Leaves room for the other app's own ear, which is about as wide as ours.
            let right = notch.map { $0.lowerBound - 52 } ?? center - 150
            tab = CGRect(x: right - ear - 2 - windowX, y: 0, width: ear + 2, height: barHeight)
        } else {
            tab = CGRect(x: windowWidth / 2 - notchWidth / 2 - ear, y: 0, width: notchWidth + 2 * ear, height: barHeight)
        }
        return ShelfLayout(
            windowSize: CGSize(width: windowWidth, height: min(ShelfLayout.tallHeight + 50, screenHeight)),
            tab: tab, shelfX: margin, shelfWidth: width, notchWidth: notchWidth, barHeight: barHeight, isBeside: isBeside
        )
    }

    private func windowFrame(on screen: NSScreen, layout: ShelfLayout) -> NSRect {
        var center = screen.frame.midX
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea { center = (left.maxX + right.minX) / 2 }
        return NSRect(
            x: center - layout.windowSize.width / 2, y: screen.frame.maxY - layout.windowSize.height,
            width: layout.windowSize.width, height: layout.windowSize.height
        )
    }

    /// The closed tab, in screen coordinates.
    var tabFrame: NSRect {
        guard let panel else { return .zero }
        let tab = controller.shelfLayout.tab
        return NSRect(x: panel.frame.minX + tab.minX, y: panel.frame.maxY - tab.height, width: tab.width, height: tab.height)
    }

    /// The open shelf, in screen coordinates. One point taller, so the very top edge of the screen counts.
    var shelfFrame: NSRect {
        guard let panel else { return .zero }
        let layout = controller.shelfLayout
        let height = controller.shelfOpenHeight
        return NSRect(x: panel.frame.minX + layout.shelfX, y: panel.frame.maxY - height, width: layout.shelfWidth, height: height + 1)
    }
}
