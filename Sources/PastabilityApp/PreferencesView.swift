import AppKit
import PastabilityCore
import SwiftUI

struct PreferencesView: View {
    @Bindable var controller: PastabilityController

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label("Island & General", systemImage: "rectangle.topthird.inset.filled") }

            screenshotsAndBackupTab
                .tabItem { Label("Capture & Backup", systemImage: "camera.viewfinder") }

            privacyTab
                .tabItem { Label("Privacy & Secrets", systemImage: "shield.lefthalf.filled") }

            aboutTab
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 540, height: 430)
        .onAppear {
            controller.launchAtLoginUI = controller.launchAtLoginEnabled
        }
    }

    private var generalTab: some View {
        Form {
            Section("Top-Left Black Island (Atoll-Safe)") {
                Toggle("Show Top-Left Black Island", isOn: Binding(
                    get: { controller.settings.notchShelfEnabled },
                    set: { val in controller.updateSettings { $0.notchShelfEnabled = val } }
                ))
                Toggle("Auto-expand Island on hover", isOn: Binding(
                    get: { controller.settings.islandAutoExpandOnHover },
                    set: { val in controller.updateSettings { $0.islandAutoExpandOnHover = val } }
                ))
                Toggle("Auto-paste into active app on Paste / Return", isOn: Binding(
                    get: { controller.settings.autoPasteOnSelect },
                    set: { val in controller.updateSettings { $0.autoPasteOnSelect = val } }
                ))
                Toggle("Subtle copy sound feedback", isOn: Binding(
                    get: { controller.settings.playSubtleSounds },
                    set: { val in controller.updateSettings { $0.playSubtleSounds = val } }
                ))
                Toggle("Show Pastability in Dock", isOn: Binding(
                    get: { controller.settings.showDockIcon },
                    set: { val in controller.updateSettings { $0.showDockIcon = val } }
                ))
                Toggle("Launch Pastability at Login", isOn: Binding(
                    get: { controller.launchAtLoginUI },
                    set: { val in
                        controller.launchAtLoginUI = val
                        controller.setLaunchAtLogin(val)
                    }
                ))
                Picker("Archive Retention Limit", selection: Binding(
                    get: { controller.settings.maxHistoryCount },
                    set: { val in controller.updateSettings { $0.maxHistoryCount = val } }
                )) {
                    Text("Unlimited (Forever Archive)").tag(0)
                    Text("1,000 Clips").tag(1000)
                    Text("5,000 Clips (Recommended)").tag(5000)
                    Text("10,000 Clips").tag(10000)
                }
            }

            Section("Global Shortcuts") {
                LabeledContent("Toggle Top-Left Black Island") {
                    Text("⌃⌘V  or  ⌃⌘N").font(.system(.body, design: .monospaced)).bold()
                }
                LabeledContent("Extract Screen Text (Vision OCR)") {
                    Text("⌃⌘T").font(.system(.body, design: .monospaced)).bold()
                }
                LabeledContent("Paste Next from Sequential Queue") {
                    Text("⌃⌘B").font(.system(.body, design: .monospaced)).bold()
                }
                LabeledContent("Smart Paste & 27 Transforms") {
                    Text("⌘K").font(.system(.body, design: .monospaced)).bold()
                }
            }

            Section("Auto-Paste Permission") {
                HStack {
                    Image(systemName: controller.isAccessibilityTrusted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(controller.isAccessibilityTrusted ? .green : PastabilityTheme.craftOrange)
                    Text(controller.isAccessibilityTrusted
                         ? "Accessibility granted — instant auto-paste active."
                         : "Optional: Grant Accessibility for 1-click auto-paste (Copy Back works immediately without it).")
                        .font(.caption)
                    Spacer()
                    if !controller.isAccessibilityTrusted {
                        Button("Enable…") { controller.requestAccessibilityPermission() }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var screenshotsAndBackupTab: some View {
        Form {
            Section("Screenshot Auto-Indexing & Vision OCR") {
                Toggle("Watch Desktop for new screenshots", isOn: Binding(
                    get: { controller.settings.watchDesktopScreenshots },
                    set: { val in controller.updateSettings { $0.watchDesktopScreenshots = val } }
                ))
                Toggle("Watch Downloads for new screenshots", isOn: Binding(
                    get: { controller.settings.watchDownloadsScreenshots },
                    set: { val in controller.updateSettings { $0.watchDownloadsScreenshots = val } }
                ))
                Text("New screenshots and dropped images are automatically indexed with on-device Vision OCR so text inside images is instantly searchable.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Local Backups (Documents/Pastability Backups)") {
                Toggle("Daily automatic backup to Documents", isOn: Binding(
                    get: { controller.settings.autoBackupToDocuments },
                    set: { val in controller.updateSettings { $0.autoBackupToDocuments = val } }
                ))
                HStack {
                    if let last = controller.settings.lastBackupDate {
                        Text("Last backup: \(last.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("No backup written yet")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Backup Now") { controller.runBackupNow() }
                    Button("Open Folder") { controller.openBackupsFolder() }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var privacyTab: some View {
        Form {
            Section("Secret Shield & Local-Only Guarantee") {
                Toggle("Auto-blur detected API keys, JWTs & secrets", isOn: Binding(
                    get: { controller.settings.blurSensitiveClips },
                    set: { val in controller.updateSettings { $0.blurSensitiveClips = val } }
                ))
                Text("Everything stays 100% locally on your Mac. Pastability makes zero network requests and offers 1-tap masked copy for detected keys.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Excluded Apps (Bundle IDs)") {
                HStack {
                    TextField("e.g. com.example.Vault", text: $controller.newExcludedBundle)
                    Button("Add") {
                        let trimmed = controller.newExcludedBundle.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty, !controller.settings.excludedBundleIDs.contains(trimmed) else { return }
                        controller.updateSettings { $0.excludedBundleIDs.append(trimmed) }
                        controller.newExcludedBundle = ""
                    }
                }
                List {
                    ForEach(controller.settings.excludedBundleIDs, id: \.self) { bid in
                        HStack {
                            Text(bid).font(.system(size: 12, design: .monospaced))
                            Spacer()
                            Button(role: .destructive) {
                                controller.updateSettings { $0.excludedBundleIDs.removeAll { $0 == bid } }
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: 110)
            }

            Section("History") {
                Button("Clear All Unpinned History (Undoable)", role: .destructive) {
                    controller.clearUnpinnedHistory()
                }
            }
        }
        .formStyle(.grouped)
    }

    private var aboutTab: some View {
        VStack(spacing: 14) {
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 92, height: 92)
            }
            Text("Pastability")
                .font(.system(size: 24, weight: .black))
            Text("Version 2.0.0 · Top-Left Black Clipboard Island & Studio")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.secondary)
            Text("Pure-black top-left Dynamic Island designed to sit harmoniously alongside Atoll. Features rich text/image/file scroll gallery, dynamic snippets, offline QR handoff, API secret redaction, 27 smart transforms, Vision OCR, and sequential paste queue.")
                .font(.system(size: 12.5))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
