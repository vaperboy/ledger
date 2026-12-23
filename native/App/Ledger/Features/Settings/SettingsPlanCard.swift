import SwiftUI

struct SettingsPlanCard: View {
    @Environment(Entitlements.self) private var ent
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            card
            #if DEBUG
            Button("Debug plan: " + ent.debugMode.rawValue) { cycleDebugPlan() }
                .buttonStyle(MBQuietButtonStyle())
            #endif
        }
    }

    private var card: some View {
        let stacks: Bool = type.isAccessibilitySize
        let layout: AnyLayout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s)) : AnyLayout(HStackLayout(spacing: MB.Space.m))
        return layout {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Your plan").mbText(.overline, color: MB.brassHi)
                Text(planName).mbText(.cardTitle, color: MB.inkBright)
                if let end = ent.plusRenews {
                    Text("Renews " + end.formatted(date: .abbreviated, time: .omitted)).mbText(.caption, color: MB.ink)
                }
                Text(passLine).mbText(.caption, color: MB.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-pass-line")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            action
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .mbFeatureCard()
    }

    @ViewBuilder private var action: some View {
        if ent.isPlus {
            Button("Manage") { Task { await ent.manageSubscription() } }
                .buttonStyle(MBSecondaryButtonStyle(size: .small, onGold: true))
        } else {
            Button("See plans") { ent.paywall = PaywallRequest(title: "Ledger Pro", feature: nil) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small, onGold: true))
        }
    }

    private var passLine: String {
        SeasonModel.shared.premiumClaimable(plus: ent.isPlus, founder: ent.isFounder) ? "Season Pass premium track: open" : "Season Pass premium track: not included"
    }

    private var planName: String {
        if ent.isPlus { return "Plus" }
        if ent.isFounder { return "Founder" }
        if ent.ownsPro { return "Pro" }
        return ent.hasPass ? "Pro for a day" : "Free"
    }

    #if DEBUG
    private func cycleDebugPlan() {
        let all = Entitlements.DebugMode.allCases
        let next: Int = ((all.firstIndex(of: ent.debugMode) ?? 0) + 1) % all.count
        ent.setDebug(all[next])
    }
    #endif
}
