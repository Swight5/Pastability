import AppKit
import PastabilityCore
import SwiftUI

private final class KeyableIslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Zero-freeze Top-Left Pure-Black Island Controller (Atoll-Safe Geometry):
/// - Matches Atoll's window layer (27 = statusWindow + 2) so it is always crisp & visible.
/// - Collapsed: tiny 32×32 logo-only badge at top-left (x = 8, just below the 32px menu bar) — blocks nothing.
/// - Expanded: 418×620 Machine-Craft Scroll Drum (x = 8..426), leaving a clean gap before Atoll (x = 436..1076).
final class NotchShelfController {
    private let controller: PastabilityController
    private var panel: KeyableIslandPanel?
    private var hoverPollTimer: Timer?
    private var clickOutsideMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var collapseDeadline: Date?
    private var isAnimatingFrame: Bool = false
    private var openedByHoverOnly: Bool = false

    // Extra 10px transparent padding around SwiftUI chassis so rounded/dog-ear corners & soft shadows
    // render with ZERO macOS rectangular window-frame artifacts!
    private let shadowPad: CGFloat = 10
    private let leftMargin: CGFloat = 6
    private let collapsedSize = NSSize(width: 44, height: 44) // 32x32 crisp logo inside 6px shadow margin
    private let expandedSize = NSSize(width: 432, height: 632) // 412x612 chassis inside 10px shadow margin

    init(controller: PastabilityController) {
        self.controller = controller
    }

    func start() {
        stop()
        mountPanelIfNeeded()

        hoverPollTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkPointerHover()
            }
        }

        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                self?.handleOutsideClick()
            }
        }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.repositionCurrentState()
            }
        }
    }

    func stop() {
        hoverPollTimer?.invalidate()
        hoverPollTimer = nil
        if let m = clickOutsideMonitor { NSEvent.removeMonitor(m); clickOutsideMonitor = nil }
        if let o = screenObserver { NotificationCenter.default.removeObserver(o); screenObserver = nil }
        collapseDeadline = nil
        panel?.close()
        panel = nil
        controller.islandIsExpanded = false
    }

    func togglePinnedOpen() {
        if controller.islandIsExpanded {
            controller.islandPinnedOpen = false
            collapse()
        } else {
            expand(activateForTyping: true, fromHover: false)
        }
    }

    func expand(activateForTyping: Bool = false, fromHover: Bool = false) {
        collapseDeadline = nil
        mountPanelIfNeeded()
        guard let panel, let screen = targetScreen() else { return }

        controller.rememberFrontmostAppIfExternal()
        openedByHoverOnly = fromHover && !activateForTyping
        let targetFrame = islandFrame(on: screen, expanded: true)

        if !controller.islandIsExpanded {
            isAnimatingFrame = true
            controller.islandIsExpanded = true
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.20
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.20, 1.0, 0.32, 1.0)
                panel.animator().setFrame(targetFrame, display: true)
            }, completionHandler: {
                Task { @MainActor in
                    self.isAnimatingFrame = false
                }
            })
        } else if panel.frame != targetFrame {
            panel.setFrame(targetFrame, display: true)
        }

        if activateForTyping {
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.orderFrontRegardless()
        }
    }

    func collapse() {
        collapseDeadline = nil
        openedByHoverOnly = false
        guard let panel, let screen = targetScreen() else { return }
        guard controller.islandIsExpanded else { return }

        isAnimatingFrame = true
        controller.islandIsExpanded = false
        controller.islandExpandedClipID = nil
        controller.qrPreviewClipID = nil
        controller.showingNewSnippetComposer = false
        controller.showingNewWorkspaceComposer = false
        controller.showingQuickNoteComposer = false

        let targetFrame = islandFrame(on: screen, expanded: false)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0.0, 0.2, 1.0)
            panel.animator().setFrame(targetFrame, display: true)
        }, completionHandler: {
            Task { @MainActor in
                self.isAnimatingFrame = false
            }
        })
    }

    private func mountPanelIfNeeded() {
        guard controller.settings.notchShelfEnabled else {
            panel?.orderOut(nil)
            return
        }
        guard panel == nil, let screen = targetScreen() else {
            if let panel, !panel.isVisible { panel.orderFrontRegardless() }
            return
        }

        let initialFrame = islandFrame(on: screen, expanded: controller.islandIsExpanded)
        let p = KeyableIslandPanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        // Disable rectangular AppKit shadow box; SwiftUI draws a crisp custom shadow around the DogEar shape
        p.hasShadow = false
        // Match Atoll's layer (27 = statusWindow + 2) so Pastability is always cleanly visible
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 2)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.hidesOnDeactivate = false
        p.contentView = NSHostingView(
            rootView: TopLeftIslandView(
                controller: controller,
                onRequestExpand: { [weak self] activate in self?.expand(activateForTyping: activate, fromHover: false) },
                onRequestCollapse: { [weak self] in
                    self?.controller.islandPinnedOpen = false
                    self?.collapse()
                }
            )
        )
        p.orderFrontRegardless()
        self.panel = p
    }

    private func repositionCurrentState() {
        guard let panel, let screen = targetScreen() else { return }
        panel.setFrame(islandFrame(on: screen, expanded: controller.islandIsExpanded), display: true)
    }

    private var hasBlockingModalOpen: Bool {
        controller.islandPinnedOpen
            || controller.showingSmartActions
            || controller.isEditingSelectedClip
            || controller.showingNewSnippetComposer
            || controller.showingNewWorkspaceComposer
            || controller.showingQuickNoteComposer
    }

    private func checkPointerHover() {
        guard !isAnimatingFrame else { return }
        guard controller.settings.notchShelfEnabled else {
            if panel?.isVisible == true { panel?.orderOut(nil) }
            return
        }
        guard let panel, let screen = targetScreen() else {
            mountPanelIfNeeded()
            return
        }

        let mouse = NSEvent.mouseLocation
        if !controller.islandIsExpanded {
            guard controller.settings.islandAutoExpandOnHover else { return }
            let hitRect = islandFrame(on: screen, expanded: false).insetBy(dx: -3, dy: -3)
            if hitRect.contains(mouse) {
                expand(activateForTyping: false, fromHover: true)
            }
            return
        }

        // Only auto-collapse on pointer exit when opened passively by hover (never yank shut after click / ⌃⌘V!)
        guard openedByHoverOnly, !hasBlockingModalOpen else {
            collapseDeadline = nil
            return
        }

        let safeRect = panel.frame.insetBy(dx: -24, dy: -22)
        if safeRect.contains(mouse) {
            collapseDeadline = nil
        } else {
            let now = Date()
            if let deadline = collapseDeadline {
                if now >= deadline {
                    collapse()
                }
            } else {
                collapseDeadline = now.addingTimeInterval(0.45)
            }
        }
    }

    private func handleOutsideClick() {
        guard controller.islandIsExpanded,
              !hasBlockingModalOpen,
              let panel
        else { return }
        if !panel.frame.contains(NSEvent.mouseLocation) {
            collapse()
        }
    }

    private func targetScreen() -> NSScreen? {
        NSScreen.screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.main ?? NSScreen.screens.first
    }

    /// Top-left corner directly below the 32px menu bar bezel:
    /// - Collapsed: 32×32 logo badge at (x=8, y_cg=34) -> never blocks Apple  menu or app menu items.
    /// - Expanded: 418×620 at (x=8..426) -> guaranteed 10px clear of Atoll (x=436..1076) even when both are open!
    private func islandFrame(on screen: NSScreen, expanded: Bool) -> NSRect {
        let menuBarH = max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY, 28)
        let topAnchor = screen.frame.maxY - menuBarH + 4
        let x = screen.frame.minX + leftMargin - shadowPad

        if !expanded {
            return NSRect(x: x + 4, y: topAnchor - collapsedSize.height, width: collapsedSize.width, height: collapsedSize.height)
        }
        let maxW = min(expandedSize.width, max(370, screen.frame.width * 0.34))
        let maxH = min(expandedSize.height, topAnchor - screen.visibleFrame.minY - 8)
        return NSRect(x: x, y: topAnchor - maxH, width: maxW, height: maxH)
    }
}
