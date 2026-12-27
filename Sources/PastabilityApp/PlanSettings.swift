import AppKit
import PastabilityCore
import SwiftUI

struct PlanSettings: View {
    @Bindable var controller: PastabilityController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PlanSlip(plan: controller.plan)
                VStack(alignment: .leading, spacing: 13) {
                    Text(controller.plan.hasPro ? "Included" : "What Pro adds").font(.system(size: 13, weight: .semibold))
                    ForEach(ProFeature.allCases) { feature in
                        FeatureRow(feature: feature, isRequested: controller.requestedFeature == feature)
                    }
                }
                actions
            }
            .padding(24)
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch controller.plan {
        case .unrestricted:
            #if DEBUG
            VStack(alignment: .leading, spacing: 7) {
                Text("Ready to sell it?").font(.system(size: 13, weight: .semibold))
                Text("Create your signing key once, then rebuild. New copies get a \(LicenseConfig.trialDays)-day trial and accept the license keys you issue.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("swift run PastabilityLicense keygen")
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .font(.system(size: 12.5))
            #else
            EmptyView()
            #endif
        case .pro:
            Button("Remove License from This Mac") { controller.removeLicense() }
        case .trial, .free:
            VStack(alignment: .leading, spacing: 9) {
                if let url = LicenseConfig.purchaseURL {
                    Button("Buy Pastability Pro") { NSWorkspace.shared.open(url) }
                        .buttonStyle(.slip(.primary, size: .large))
                        .padding(.bottom, 6)
                }
                Text("Have a license key?").font(.system(size: 13, weight: .semibold))
                HStack {
                    TextField("License key", text: $controller.licenseKeyDraft, prompt: Text("PSTB1…"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .onSubmit { controller.activateLicense() }
                    Button("Unlock Pro") { controller.activateLicense() }
                        .disabled(controller.licenseKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let message = controller.licenseMessage {
                    Label(message, systemImage: "exclamationmark.triangle").font(.system(size: 12)).foregroundStyle(.red)
                }
            }
        }
    }
}

/// The plan itself, on a slip of paper. Its corner is folded once it is yours to keep.
private struct PlanSlip: View {
    let plan: PlanStatus
    private let tone = SlipTone.paper

    private var title: String {
        switch plan {
        case .unrestricted: "Everything is unlocked"
        case .trial(let days): days == 1 ? "Last day of your Pro trial" : "\(days) days left in your Pro trial"
        case .free: "Pastability Free"
        case .pro: "Pastability Pro"
        }
    }

    private var detail: String {
        switch plan {
        case .unrestricted: "This build doesn’t ask for a license."
        case .trial: "When it ends, you keep every clip along with search, pins and the free transforms."
        case .free: "Unlimited clips, search, pins, screen text and \(SmartActionID.freeActions.count) transforms."
        case .pro(let license): "Licensed to \(license.licensee) since \(license.issuedAt.formatted(date: .long, time: .omitted))."
        }
    }

    private var isOwned: Bool {
        if case .pro = plan { true } else { false }
    }

    var body: some View {
        let peel: CGFloat = isOwned ? 1 : 0
        HStack(spacing: 14) {
            AppMark(size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 18, weight: .semibold)).foregroundStyle(tone.text)
                Text(detail).font(.system(size: 12.5)).foregroundStyle(tone.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 20)
        }
        .padding(18)
        .background {
            ZStack {
                SlipShape(radius: 14, fold: 30, peel: peel).fill(tone.surface)
                SlipFlap(radius: 14, fold: 30, peel: peel).fill(Brand.orange)
            }
            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
        .animation(Motion.peel, value: isOwned)
        .accessibilityElement(children: .combine)
    }
}

private struct FeatureRow: View {
    let feature: ProFeature
    let isRequested: Bool
    @StateObject private var hover = HoverState()

    private var doodle: Doodle {
        switch feature {
        case .transforms: .wand
        case .pasteQueue: .plane
        case .workspaces: .folder
        case .snippets: .scissors
        case .insights: .bulb
        }
    }

    var body: some View {
        HStack(spacing: 11) {
            PerkyDoodle(doodle: doodle, size: 28, isOn: isRequested, isHovered: hover.isOn)
            VStack(alignment: .leading, spacing: 1) {
                Text(feature.title).font(.system(size: 13, weight: .medium))
                Text(feature.detail).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(isRequested ? 9 : 0)
        .background {
            if isRequested { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Brand.orange.opacity(0.13)) }
        }
        .onHover { hover.isOn = $0 }
        .accessibilityElement(children: .combine)
    }
}
