import AppKit
import SwiftUI

@main
struct PastabilityMain {
    // Keep a strong static reference because NSApplication.delegate is weak and Swift 6 Release ARC
    // otherwise releases a local AppDelegate before app.run() executes.
    private static let sharedDelegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = sharedDelegate
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = PastabilityController()
    private var fullGallery: HistoryPanelController?
    private var topLeftIsland: NotchShelfController?
    private var hotkeys: GlobalHotkeyManager?
    private var statusItem: NSStatusItem?
    private var preferencesWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller.applyDockVisibility()

        let gallery = HistoryPanelController(controller: controller)
        let island = NotchShelfController(controller: controller)
        self.fullGallery = gallery
        self.topLeftIsland = island

        controller.onToggleIsland = { [weak island] in island?.togglePinnedOpen() }
        controller.onExpandIsland = { [weak island] activate in island?.expand(activateForTyping: activate) }
        controller.onCollapseIsland = { [weak island] in island?.collapse() }
        controller.onToggleFullGallery = { [weak gallery] in gallery?.toggle() }
        controller.onHideFullGallery = { [weak gallery] in gallery?.hide() }
        controller.onOpenPreferences = { [weak self] in self?.openPreferences() }

        setupStatusBarItem()
        island.start()
        controller.startMonitoring()

        let hk = GlobalHotkeyManager { [weak self] action in
            guard let self else { return }
            switch action {
            case .toggleHistory, .toggleNotch:
                self.topLeftIsland?.togglePinnedOpen()
            case .captureOCR:
                self.controller.triggerInteractiveScreenOCR()
            case .pasteNextQueued:
                self.controller.pasteNextFromQueue()
            }
        }
        hk.registerDefaults()
        self.hotkeys = hk

        // Open the Top-Left Black Island smoothly on launch so you immediately see it cleanly in the top-left corner
        island.expand(activateForTyping: true, fromHover: false)
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeys?.unregisterAll()
        topLeftIsland?.stop()
        controller.stopMonitoring()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        topLeftIsland?.expand(activateForTyping: true)
        return true
    }

    // MARK: - Menu Bar Status Item

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            if let iconURL = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png"),
               let img = NSImage(contentsOf: iconURL) {
                img.size = NSSize(width: 18, height: 18)
                img.isTemplate = true
                button.image = img
            } else {
                button.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "Pastability")
            }
            button.toolTip = "Pastability Top-Left Island (⌃⌘V)"
        }

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.statusItem = item
    }

    private func openPreferences() {
        if preferencesWindow == nil {
            let hosting = NSHostingController(rootView: PreferencesView(controller: controller))
            let win = NSWindow(contentViewController: hosting)
            win.title = "Pastability Preferences"
            win.styleMask = [.titled, .closable, .miniaturizable]
            win.isReleasedWhenClosed = false
            win.center()
            self.preferencesWindow = win
        }
        NSApp.activate(ignoringOtherApps: true)
        preferencesWindow?.makeKeyAndOrderFront(nil)
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let openIsland = NSMenuItem(title: "Toggle Top-Left Black Island", action: #selector(menuToggleIsland), keyEquivalent: "v")
        openIsland.keyEquivalentModifierMask = [.control, .command]
        openIsland.target = self
        menu.addItem(openIsland)

        let openFull = NSMenuItem(title: "Open Full Studio Gallery", action: #selector(menuOpenFullGallery), keyEquivalent: "g")
        openFull.keyEquivalentModifierMask = [.control, .command]
        openFull.target = self
        menu.addItem(openFull)

        let ocrItem = NSMenuItem(title: "Extract Text from Screen (OCR)", action: #selector(menuTriggerOCR), keyEquivalent: "t")
        ocrItem.keyEquivalentModifierMask = [.control, .command]
        ocrItem.target = self
        menu.addItem(ocrItem)

        let queueTitle = controller.pasteQueue.isEmpty
            ? "Paste Next in Queue (Empty)"
            : "Paste Next in Queue (\(controller.pasteQueue.count) left)"
        let queueItem = NSMenuItem(title: queueTitle, action: #selector(menuPasteNextQueue), keyEquivalent: "b")
        queueItem.keyEquivalentModifierMask = [.control, .command]
        queueItem.isEnabled = !controller.pasteQueue.isEmpty
        queueItem.target = self
        menu.addItem(queueItem)

        menu.addItem(.separator())

        let recentHeader = NSMenuItem(title: "Recent Clips (Click to Copy Back)", action: nil, keyEquivalent: "")
        recentHeader.isEnabled = false
        menu.addItem(recentHeader)

        for clip in controller.items.prefix(8) {
            let stamp = PastabilityDateFormat.cardStamp(clip.createdAt)
            let displayTitle = controller.isClipSensitive(clip) ? "•••••• (Protected Secret)" : String(clip.title.prefix(36))
            let label = (clip.isPinned ? "★ " : "") + displayTitle + "  [\(stamp)]"
            let clipMenu = NSMenuItem(title: label, action: #selector(menuPasteRecent(_:)), keyEquivalent: "")
            clipMenu.representedObject = clip.id
            clipMenu.target = self
            menu.addItem(clipMenu)
        }

        menu.addItem(.separator())

        let pauseItem = NSMenuItem(
            title: controller.isPaused ? "Resume Clipboard Capture" : "Pause Clipboard Capture",
            action: #selector(menuTogglePause),
            keyEquivalent: ""
        )
        pauseItem.target = self
        menu.addItem(pauseItem)

        let backupItem = NSMenuItem(title: "Backup Now to Documents", action: #selector(menuBackupNow), keyEquivalent: "")
        backupItem.target = self
        menu.addItem(backupItem)

        let prefsItem = NSMenuItem(title: "Preferences…", action: #selector(menuOpenPrefs), keyEquivalent: ",")
        prefsItem.target = self
        menu.addItem(prefsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Pastability", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func menuToggleIsland() {
        topLeftIsland?.togglePinnedOpen()
    }

    @objc private func menuOpenFullGallery() {
        fullGallery?.toggle()
    }

    @objc private func menuTriggerOCR() {
        controller.triggerInteractiveScreenOCR()
    }

    @objc private func menuPasteNextQueue() {
        controller.pasteNextFromQueue()
    }

    @objc private func menuPasteRecent(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let clip = controller.items.first(where: { $0.id == id })
        else { return }
        controller.rememberFrontmostAppIfExternal()
        controller.pasteItem(clip)
    }

    @objc private func menuTogglePause() {
        controller.isPaused.toggle()
        controller.toastHUD.show(
            message: controller.isPaused ? "Clipboard capture paused" : "Clipboard capture resumed",
            symbol: controller.isPaused ? "pause.circle.fill" : "play.circle.fill"
        )
    }

    @objc private func menuBackupNow() {
        controller.runBackupNow()
    }

    @objc private func menuOpenPrefs() {
        openPreferences()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }
}
