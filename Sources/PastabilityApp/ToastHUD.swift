import AppKit
import SwiftUI

final class ToastHUD {
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func show(message: String, symbol: String = "checkmark.circle.fill", color: Color? = nil) {
        dismissTask?.cancel()
        panel?.close()

        let hosting = NSHostingView(rootView: ToastView(message: message, symbol: symbol, color: color))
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
            try? await Task.sleep(for: .milliseconds(1900))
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

struct ToastView: View {
    let message: String
    let symbol: String
    /// A color this is about, shown in place of the usual highlight.
    var color: Color?
    private var tone: SlipTone { .paper }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(color == nil ? Brand.onOrange : .clear)
                .frame(width: 24, height: 24)
                .background(color ?? Brand.orange, in: Circle())
                .overlay(Circle().stroke(Brand.ink, lineWidth: 1.5))
            Text(message).foregroundStyle(tone.text)
        }
        .font(.system(size: 13, weight: .bold, design: .rounded))
        .symbolRenderingMode(.monochrome)
        .padding(.leading, 10)
        .padding(.trailing, 17)
        .frame(height: 42)
        .background {
            ZStack {
                shape.fill(Brand.cobalt).overlay(shape.stroke(Brand.ink, lineWidth: 2)).offset(x: -4, y: -4)
                shape.fill(tone.surface).overlay(shape.stroke(Brand.ink, lineWidth: 2))
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
        }
        .padding(24)
    }
}
