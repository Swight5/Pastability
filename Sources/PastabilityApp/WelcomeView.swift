import AppKit
import PastabilityCore
import SwiftUI

final class WelcomeProgress: ObservableObject {
    @Published var copiedClip: ClipItem?
    @Published var openedIsland = false
}

/// Shown once, on a new install. Each step ticks itself off when you actually do it.
struct WelcomeView: View {
    let controller: PastabilityController
    let onFinish: () -> Void

    @StateObject private var progress = WelcomeProgress()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let tone = SlipTone.ink

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 18) {
                AppMark(size: 92)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Copy now,\npaste whenever").font(.system(size: 26, weight: .heavy)).lineSpacing(-3).foregroundStyle(tone.text)
                    Text("Everything you copy stays on this Mac.").font(.system(size: 13.5, weight: .medium)).foregroundStyle(tone.secondary)
                }
            }
            .padding(.bottom, 20)

            VStack(spacing: 10) {
                step(
                    isDone: progress.copiedClip != nil, title: "Copy something",
                    detail: progress.copiedClip.map { "Saved: \($0.displayTitle(concealed: controller.isConcealed($0)))" }
                        ?? "Go to any app and press ⌘C. This step ticks itself off."
                ) { EmptyView() }
                step(
                    isDone: progress.openedIsland, title: "Open your clips",
                    detail: "Point at the logo by the notch, or press ⌃⌘V anywhere."
                ) {
                    Button("Open") { controller.onExpandIsland?(true) }.buttonStyle(.slip())
                }
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    step(
                        isDone: controller.isAccessibilityTrusted, title: "Let it paste for you (optional)",
                        detail: "With Accessibility access, picking a clip pastes it straight into your app."
                    ) {
                        Button("Allow…") { controller.requestAccessibilityPermission() }.buttonStyle(.slip())
                    }
                }
            }

            Spacer(minLength: 16)
            HStack {
                Toggle("Open at login", isOn: Binding(
                    get: { controller.launchAtLoginUI },
                    set: {
                        controller.setLaunchAtLogin($0)
                        controller.launchAtLoginUI = controller.launchAtLoginEnabled
                    }
                ))
                .foregroundStyle(tone.secondary)
                Spacer()
                Button("Start Using Pastability", action: onFinish)
                    .buttonStyle(.slip(.primary, size: .large))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.init(top: 40, leading: 32, bottom: 28, trailing: 32))
        .frame(width: 560, height: 500)
        .background {
            ZStack {
                Color(hex: 0x0D0C0B)
                Halftone(color: Brand.cobalt.opacity(0.55), spacing: 11, largest: 4).frame(width: 300, height: 190).scaleEffect(x: 1, y: -1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .ignoresSafeArea()
        .fontDesign(.rounded)
        .environment(\.slipTone, tone)
        .symbolRenderingMode(.monochrome)
        .preferredColorScheme(.dark)
        .tint(Brand.orange)
        .onAppear { controller.launchAtLoginUI = controller.launchAtLoginEnabled }
        .onChange(of: controller.newlyCapturedID) { _, id in
            withAnimation(reduceMotion ? nil : Motion.glide) { progress.copiedClip = controller.items.first { $0.id == id } }
        }
        .onChange(of: controller.islandIsExpanded) { _, isOpen in
            if isOpen { withAnimation(reduceMotion ? nil : Motion.glide) { progress.openedIsland = true } }
        }
    }

    private func step(isDone: Bool, title: String, detail: String, @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: 13) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 19))
                .foregroundStyle(isDone ? tone.success : tone.tertiary)
                .contentTransition(.symbolEffect(.replace))
                .accessibilityLabel(isDone ? "Done" : "Not done")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .bold)).foregroundStyle(tone.text)
                Text(detail).font(.system(size: 12.5)).foregroundStyle(tone.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !isDone { action() }
        }
        .padding(.leading, 15)
        .padding(.trailing, isDone ? 28 : 15)
        .frame(height: 68)
        .background {
            SlipBackground(tone: tone, radius: 14, fold: 22, peel: isDone ? 1 : 0, copyOffset: isDone ? 1 : 0)
        }
    }
}
