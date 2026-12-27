import AppKit
import PastabilityCore
import SwiftUI

@main
struct PastabilityMain {
    // Keep a strong static reference because NSApplication.delegate is weak and Swift 6 Release ARC
    // otherwise releases a local AppDelegate before app.run() executes.
    private static let sharedDelegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        #if DEBUG
        if DebugSnapshots.runIfRequested() { return }
        #endif
        app.delegate = sharedDelegate
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = PastabilityController(store: .forThisLaunch, pasteboard: .forThisLaunch)
    private var fullGallery: HistoryPanelController?
    private var shelf: NotchShelfController?
    private var hotkeys: GlobalHotkeyManager?
    private var statusItem: NSStatusItem?
    private var preferencesWindow: NSWindow?
    private var settingsTabs: SettingsTabController?
    private var welcomeWindow: NSWindow?
    private var registered: (shortcuts: ShortcutMap, quickPaste: Bool)?
    private var areShortcutsPaused = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller.applyDockVisibility()

        let gallery = HistoryPanelController(controller: controller)
        let island = NotchShelfController(controller: controller)
        self.fullGallery = gallery
        self.shelf = island

        controller.onToggleIsland = { [weak island] in island?.togglePinnedOpen() }
        controller.onExpandIsland = { [weak island] activate in island?.expand(activateForTyping: activate) }
        controller.onCollapseIsland = { [weak island] in island?.collapse() }
        controller.onToggleFullGallery = { [weak gallery] in gallery?.toggle() }
        controller.onHideFullGallery = { [weak gallery] in gallery?.hide() }
        controller.onOpenPreferences = { [weak self] in self?.openPreferences() }
        controller.onSettingsChanged = { [weak self] in self?.applySettings() }
        controller.onOpenQuiz = { [weak self] in self?.openWelcome() }
        controller.onPauseShortcuts = { [weak self] isPaused in
            self?.areShortcutsPaused = isPaused
            self?.applyShortcuts()
        }
        DragExports.clear()

        NSApp.mainMenu = makeMainMenu()
        setupStatusBarItem()
        island.start()
        controller.startMonitoring()

        let hk = GlobalHotkeyManager { [weak self] press in
            guard let self else { return }
            switch press.action {
            case .shelf, .shelfToo: self.toggleIsland()
            case .studio: self.fullGallery?.toggle()
            case .screenText: self.controller.triggerInteractiveScreenOCR()
            case .pickColor: self.controller.pickColorFromScreen()
            case .pasteNext: self.controller.pasteNextFromQueue()
            case .quickPaste: self.controller.quickPaste(press.number)
            }
        }
        #if DEBUG
        // For watching a test copy without taking the keyboard or shortcuts from anyone.
        if ProcessInfo.processInfo.environment["PASTABILITY_QUIET"] != nil {
            controller.islandPinnedOpen = true
            shelf?.expand()
            return
        }
        #endif
        self.hotkeys = hk
        applySettings()

        // Once after an update, the quiz is offered to people who already use Pastability.
        if !controller.settings.hasSeenWelcome || (!controller.settings.hasSeenQuiz && !wasOpenedAtLogin) {
            openWelcome()
        } else if !wasOpenedAtLogin {
            island.expand(activateForTyping: true)
        }
    }

    /// Starting with the Mac should be quiet, so the shelf only opens when someone opened the app.
    private var wasOpenedAtLogin: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    private func applySettings() {
        shelf?.refresh()
        applyShortcuts()
    }

    private func applyShortcuts() {
        guard let hotkeys else { return }
        if areShortcutsPaused {
            registered = nil
            return hotkeys.unregisterAll()
        }
        let settings = controller.settings
        if let registered, registered.shortcuts == settings.shortcuts, registered.quickPaste == settings.quickPasteEnabled { return }
        registered = (settings.shortcuts, settings.quickPasteEnabled)
        hotkeys.register(settings.shortcuts, quickPaste: settings.quickPasteEnabled)
        NSApp.mainMenu = makeMainMenu()
    }

    /// With the shelf turned off, its shortcut opens the studio instead.
    private func toggleIsland() {
        if controller.settings.notchShelfEnabled {
            shelf?.togglePinnedOpen()
        } else {
            fullGallery?.toggle()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeys?.unregisterAll()
        shelf?.stop()
        controller.stopMonitoring()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if controller.settings.notchShelfEnabled {
            shelf?.expand(activateForTyping: true)
        } else {
            fullGallery?.show()
        }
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
            button.toolTip = "Pastability"
        }

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.statusItem = item
    }

    private func openPreferences() {
        if preferencesWindow == nil {
            let tabs = SettingsTabController(controller: controller)
            let win = NSWindow(contentViewController: tabs)
            win.setContentSize(SettingsTabController.paneSize)
            win.styleMask = [.titled, .closable, .miniaturizable]
            win.toolbarStyle = .preference
            settingsTabs = tabs
            win.isReleasedWhenClosed = false
            win.center()
            self.preferencesWindow = win
        }
        settingsTabs?.showCurrentTab()
        preferencesWindow?.title = controller.settingsTab.title
        NSApp.activate(ignoringOtherApps: true)
        preferencesWindow?.makeKeyAndOrderFront(nil)
    }

    private func openWelcome() {
        if let welcomeWindow {
            NSApp.activate(ignoringOtherApps: true)
            return welcomeWindow.makeKeyAndOrderFront(nil)
        }
        let quiz = QuizModel(controller: controller, isFirstRun: !controller.settings.hasSeenWelcome)
        let view = WelcomeView(controller: controller, quiz: quiz) { [weak self] in self?.welcomeWindow?.close() }
        let hosting = NSHostingController(rootView: view)
        hosting.safeAreaRegions = []  // The view draws under the title bar, so don't add room for it.
        let win = NSWindow(contentViewController: hosting)
        win.title = "Welcome to Pastability"
        win.styleMask = [.titled, .closable, .fullSizeContentView]
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = false  // Dragging moves the cards in the quiz.
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()
        welcomeWindow = win
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    // MARK: - Main menu

    /// Text fields only answer ⌘X, ⌘V and friends when an Edit menu defines them.
    private func makeMainMenu() -> NSMenu {
        func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.submenu = menu
            return item
        }
        func item(_ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command, target: AnyObject? = nil) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            item.target = target
            return item
        }

        let menu = NSMenu()
        menu.addItem(submenu("Pastability", [
            item("About Pastability", #selector(menuAbout), target: self),
            .separator(),
            item("Settings…", #selector(menuOpenPrefs), ",", target: self),
            item("Make It Mine…", #selector(menuOpenQuiz), target: self),
            .separator(),
            item("Hide Pastability", #selector(NSApplication.hide(_:)), "h"),
            item("Quit Pastability", #selector(menuQuit), "q", target: self)
        ]))
        menu.addItem(submenu("Edit", [
            item("Undo", Selector(("undo:")), "z"),
            item("Redo", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a")
        ]))
        menu.addItem(submenu("Clips", [
            keyed("Open Shelf", #selector(menuToggleIsland), .shelf),
            keyed("Open Studio", #selector(menuOpenFullGallery), .studio),
            keyed("Copy Text from Screen", #selector(menuTriggerOCR), .screenText),
            keyed("Pick a Color from Screen", #selector(menuPickColor), .pickColor),
            keyed("Paste Next in Queue", #selector(menuPasteNextQueue), .pasteNext)
        ]))
        menu.addItem(submenu("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Close", #selector(NSWindow.performClose(_:)), "w")
        ]))
        return menu
    }

    /// A menu item that shows the keys chosen in Settings.
    private func keyed(_ title: String, _ selector: Selector, _ action: ShortcutAction) -> NSMenuItem {
        let keys = KeyNames.menuKey(controller.settings.shortcuts[action])
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: keys.key)
        item.keyEquivalentModifierMask = keys.modifiers
        item.target = self
        return item
    }

    @objc private func menuOpenQuiz() { openWelcome() }

    @objc private func menuPickColor() {
        controller.pickColorFromScreen()
    }

    @objc private func menuAbout() {
        controller.settingsTab = .about
        openPreferences()
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow === welcomeWindow else { return }
        controller.updateSettings {
            $0.hasSeenWelcome = true
            $0.hasSeenQuiz = true
        }
        welcomeWindow = nil
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        menu.addItem(keyed("Open Shelf", #selector(menuToggleIsland), .shelf))
        menu.addItem(keyed("Open Studio", #selector(menuOpenFullGallery), .studio))
        menu.addItem(keyed("Copy Text from Screen", #selector(menuTriggerOCR), .screenText))
        menu.addItem(keyed("Pick a Color from Screen", #selector(menuPickColor), .pickColor))
        let left = controller.pasteQueue.count
        let queueItem = keyed(left == 0 ? "Paste Next in Queue" : "Paste Next in Queue (\(left) left)", #selector(menuPasteNextQueue), .pasteNext)
        queueItem.isEnabled = left > 0
        menu.addItem(queueItem)

        menu.addItem(.separator())

        let recentHeader = NSMenuItem(title: "Recent Clips", action: nil, keyEquivalent: "")
        recentHeader.isEnabled = false
        menu.addItem(recentHeader)

        for clip in controller.quickPasteItems.prefix(8) {
            let title = clip.displayTitle(concealed: controller.isClipSensitive(clip))
            let label = title.count > 44 ? title.prefix(44).trimmingCharacters(in: .whitespaces) + "…" : title
            let clipMenu = NSMenuItem(title: label, action: #selector(menuPasteRecent(_:)), keyEquivalent: "")
            clipMenu.representedObject = clip.id
            clipMenu.image = controller.settings.look.icons == .stickers
                ? (clip.isPinned ? Doodle.pin : clip.kind.doodle).image(size: 18)
                : NSImage(systemSymbolName: clip.isPinned ? "pin.fill" : clip.kind.symbolName, accessibilityDescription: nil)
            clipMenu.target = self
            menu.addItem(clipMenu)
        }

        menu.addItem(.separator())

        let pauseItem = NSMenuItem(
            title: controller.isPaused ? "Resume Saving Clips" : "Pause Saving Clips",
            action: #selector(menuTogglePause),
            keyEquivalent: ""
        )
        pauseItem.target = self
        menu.addItem(pauseItem)

        let backupItem = NSMenuItem(title: "Back Up Now", action: #selector(menuBackupNow), keyEquivalent: "")
        backupItem.target = self
        menu.addItem(backupItem)

        let prefsItem = NSMenuItem(title: "Settings…", action: #selector(menuOpenPrefs), keyEquivalent: ",")
        prefsItem.target = self
        menu.addItem(prefsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Pastability", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func menuToggleIsland() {
        toggleIsland()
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
            message: controller.isPaused ? "Paused. New copies won’t be saved." : "Saving clips again",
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

extension LocalVaultStore {
    /// The real vault, except in development builds that point somewhere else for testing.
    static var forThisLaunch: LocalVaultStore {
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["PASTABILITY_VAULT"] {
            let base = URL(fileURLWithPath: path, isDirectory: true)
            return LocalVaultStore(baseDirectory: base, backupDirectory: base.appendingPathComponent("Backups"))
        }
        #endif
        return LocalVaultStore()
    }
}

extension NSPasteboard {
    /// The real clipboard, except in development builds using a test vault.
    static var forThisLaunch: NSPasteboard {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PASTABILITY_VAULT"] != nil {
            return NSPasteboard(name: NSPasteboard.Name("com.pastability.test"))
        }
        #endif
        return .general
    }
}
