import AppKit
import SwiftUI

final class ToastHUD {
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func show(message: String, symbol: String = "checkmark.circle.fill") {
        dismissTask?.cancel()
        panel?.close()

        let view = HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(PastabilityTheme.craftOrange)
            Text(message)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(PastabilityTheme.studioPaper)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            Capsule()
                .fill(PastabilityTheme.archivalInk)
                .overlay(Capsule().stroke(PastabilityTheme.studioPaper.opacity(0.22), lineWidth: 1.5))
        )
        .shadow(color: .black.opacity(0.28), radius: 10, x: 0, y: 6)
        .padding(12)

        let hosting = NSHostingView(rootView: view)
        let fitting = hosting.fittingSize

        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let rect = NSRect(
            x: screenFrame.midX - fitting.width / 2,
            y: screenFrame.minY + 72,
            width: fitting.width,
            height: fitting.height
        )

        let p = NSPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.contentView = hosting
        p.alphaValue = 0
        p.orderFrontRegardless()
        self.panel = p

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            p.animator().alphaValue = 1
        }

        dismissTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1650))
            guard !Task.isCancelled else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.22
                p.animator().alphaValue = 0
            }, completionHandler: {
                Task { @MainActor in
                    p.close()
                    if self.panel === p { self.panel = nil }
                }
            })
        }
    }
}
