import AppKit
import PastabilityCore
import SwiftUI
import UniformTypeIdentifiers

/// The standard Mac settings window: one toolbar icon per pane.
final class SettingsTabController: NSTabViewController {
    static let paneSize = NSSize(width: 720, height: 640)
    private let controller: PastabilityController

    init(controller: PastabilityController) {
        self.controller = controller
        super.init(nibName: nil, bundle: nil)
        tabStyle = .toolbar
        preferredContentSize = Self.paneSize
        for tab in SettingsTab.allCases {
            let pane = NSHostingController(rootView: SettingsPane(tab: tab, controller: controller))
            pane.title = tab.title  // Also becomes the window's title.
            pane.preferredContentSize = Self.paneSize
            let item = NSTabViewItem(viewController: pane)
            item.label = tab.title
            item.image = NSImage(systemSymbolName: tab.symbolName, accessibilityDescription: nil)
            addTabViewItem(item)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func showCurrentTab() { selectedTabViewItemIndex = controller.settingsTab.rawValue }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        if let tab = SettingsTab(rawValue: selectedTabViewItemIndex) { controller.settingsTab = tab }
    }
}

struct SettingsPane: View {
    let tab: SettingsTab
    let controller: PastabilityController

    var body: some View {
        Group {
            switch tab {
            case .general: GeneralSettings(controller: controller)
            case .look: LookSettings(controller: controller)
            case .keyboard: KeyboardSettings(controller: controller)
            case .capture: CaptureSettings(controller: controller)
            case .privacy: PrivacySettings(controller: controller)
            case .plan: PlanSettings(controller: controller)
            case .about: AboutSettings()
            }
        }
        .frame(width: SettingsTabController.paneSize.width, height: SettingsTabController.paneSize.height)
        .tint(Brand.orange)
        .onAppear { controller.launchAtLoginUI = controller.launchAtLoginEnabled }
    }
}

extension PastabilityController {
    /// A binding that saves each change to one setting as it is made.
    func setting<Value>(_ keyPath: WritableKeyPath<PastabilitySettings, Value>) -> Binding<Value> {
        Binding(
            get: { self.settings[keyPath: keyPath] },
            set: { value in self.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

private struct GeneralSettings: View {
    let controller: PastabilityController

    private var quickPasteTitle: String {
        let held = controller.settings.shortcuts[.quickPaste]?.modifiers.symbols
        return held.map { "Paste a recent clip with \($0)1 to \($0)9" } ?? "Paste recent clips by number"
    }

    var body: some View {
        Form {
            Section {
                Toggle("Show the shelf at the top of the screen", isOn: controller.setting(\.notchShelfEnabled))
                Group {
                    Picker("Where it sits", selection: controller.setting(\.shelfPlacement)) {
                        Text("Automatic").tag(ShelfPlacement.automatic)
                        Text("In the notch").tag(ShelfPlacement.notch)
                        Text("Beside the notch").tag(ShelfPlacement.beside)
                    }
                    Toggle("Open it when the pointer rests on it", isOn: controller.setting(\.islandAutoExpandOnHover))
                }
                .disabled(!controller.settings.notchShelfEnabled)
                Toggle("Show in the Dock", isOn: controller.setting(\.showDockIcon))
                Toggle("Open at login", isOn: Binding(
                    get: { controller.launchAtLoginUI },
                    set: {
                        controller.setLaunchAtLogin($0)
                        controller.launchAtLoginUI = controller.launchAtLoginEnabled
                    }
                ))
            } footer: {
                SettingsNote("Automatic uses the notch, or sits beside it while another notch app is running.")
            }
            Section {
                Toggle("Paste straight into the app you were using", isOn: controller.setting(\.autoPasteOnSelect))
                if controller.settings.autoPasteOnSelect { AccessibilityRow(controller: controller) }
                Toggle("Play a sound when copying", isOn: controller.setting(\.playSubtleSounds))
            }
            Section {
                Picker("Keep", selection: controller.setting(\.maxHistoryCount)) {
                    Text("Every clip").tag(0)
                    Text("The last 1,000 clips").tag(1000)
                    Text("The last 5,000 clips").tag(5000)
                    Text("The last 10,000 clips").tag(10000)
                }
            } footer: {
                SettingsNote("Pinned clips are always kept.")
            }
            Section {
                Toggle(quickPasteTitle, isOn: controller.setting(\.quickPasteEnabled))
                HStack {
                    Button("Change Shortcuts…") {
                        controller.settingsTab = .keyboard
                        controller.onOpenPreferences?()
                    }
                    Button("Take the Quiz Again") { controller.onOpenQuiz?() }
                }
            } footer: {
                SettingsNote("The quiz asks what you use Pastability for and sets up galleries, order and colors to match.")
            }
        }
        .formStyle(.grouped)
    }
}

struct SettingsNote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Live state of the Accessibility permission, which macOS changes outside the app.
struct AccessibilityRow: View {
    let controller: PastabilityController

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            if controller.isAccessibilityTrusted {
                Label("Accessibility access is on", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
            } else {
                LabeledContent {
                    Button("Allow…") { controller.requestAccessibilityPermission() }
                } label: {
                    Text("Needs Accessibility access")
                    Text("Until then, clips are copied and you press ⌘V yourself.")
                }
            }
        }
    }
}

private struct CaptureSettings: View {
    let controller: PastabilityController

    var body: some View {
        Form {
            Section {
                Toggle("Save new screenshots from the Desktop", isOn: controller.setting(\.watchDesktopScreenshots))
                Toggle("Save new screenshots from Downloads", isOn: controller.setting(\.watchDownloadsScreenshots))
            } footer: {
                SettingsNote("Words inside screenshots become searchable. The text is read on this Mac.")
            }
            Section("Backups") {
                Toggle("Back up every day", isOn: controller.setting(\.autoBackupToDocuments))
                LabeledContent("Last backup") {
                    Text(controller.settings.lastBackupDate.map(ClipDate.full) ?? "Never")
                }
                HStack {
                    Button("Back Up Now") { controller.runBackupNow() }
                    Button("Restore…") { controller.restoreFromBackup() }
                    Spacer()
                    Button("Show in Finder") { controller.openBackupsFolder() }
                }
            }
            Section {} footer: {
                SettingsNote("Backups are saved in Documents. They hold your clips and their text, but not image files.")
            }
        }
        .formStyle(.grouped)
    }
}

private struct PrivacySettings: View {
    let controller: PastabilityController

    var body: some View {
        Form {
            Section {
                Toggle("Hide API keys and tokens until I reveal them", isOn: controller.setting(\.blurSensitiveClips))
            } footer: {
                SettingsNote("Pastability never connects to the internet. Your clips stay on this Mac.")
            }
            Section("Never save from these apps") {
                ForEach(controller.settings.excludedBundleIDs, id: \.self) { ExcludedAppRow(bundleID: $0, controller: controller) }
                Button("Add App…", action: addApp)
            }
            Section {
                Button("Clear Unpinned Clips", role: .destructive) { controller.clearUnpinnedHistory() }
            } footer: {
                SettingsNote("You can undo this for a few seconds.")
            }
        }
        .formStyle(.grouped)
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Never Save From This App"
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier,
              !controller.settings.excludedBundleIDs.contains(id) else { return }
        controller.updateSettings { $0.excludedBundleIDs.append(id) }
    }
}

private struct ExcludedAppRow: View {
    let bundleID: String
    let controller: PastabilityController

    /// Names for the password managers excluded by default, for Macs that don't have them.
    private static let knownNames = [
        "com.1password.1password": "1Password",
        "com.agilebits.onepassword7": "1Password 7",
        "com.bitwarden.desktop": "Bitwarden",
        "com.lastpass.LastPass": "LastPass",
        "org.keepassxc.keepassxc": "KeePassXC"
    ]

    var body: some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        let name = url.map { FileManager.default.displayName(atPath: $0.path) }
        LabeledContent {
            Button("Remove", systemImage: "minus.circle") {
                controller.updateSettings { $0.excludedBundleIDs.removeAll { $0 == bundleID } }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("Remove")
        } label: {
            HStack(spacing: 8) {
                if let icon = controller.appIcon(for: bundleID) {
                    Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                } else {
                    Image(systemName: "app.dashed").foregroundStyle(.secondary).frame(width: 20, height: 20)
                }
                Text(name ?? Self.knownNames[bundleID] ?? bundleID)
                if name == nil { Text("Not installed").foregroundStyle(.secondary) }
            }
        }
    }
}

private struct AboutSettings: View {
    private var version: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String).map { "Version \($0)" } ?? "Development build"
    }

    var body: some View {
        VStack(spacing: 6) {
            AppMark(size: 112)
            Text("Pastability").font(.system(size: 26, weight: .heavy, design: .rounded))
            Text(version).foregroundStyle(.secondary).textSelection(.enabled)
            Text("Everything you copy, kept on your Mac.").padding(.top, 10)
            HStack(spacing: 18) {
                Link("Website", destination: URL(string: "https://pastability-app.vercel.app")!)
                Link("Star it on GitHub", destination: URL(string: "https://github.com/Swight5/Pastability")!)
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
