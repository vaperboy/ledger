import SwiftUI

struct SettingsPlanCard: View {
    @Environment(Entitlements.self) private var ent

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            SettingsGroup(title: "Your plan", inset: 0) {
                SettingsRow(title: ent.planName) { action }
                Text(passLine).mbText(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, MB.Space.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("settings-pass-line")
                if let end = ent.plusRenews {
                    SettingsRow(title: "Renews") { Text(end.formatted(date: .abbreviated, time: .omitted)).mbText(.body, color: MB.inkSoft) }
                }
            }
            #if DEBUG
            Button("Debug plan: " + ent.debugMode.rawValue) { cycleDebugPlan() }
                .buttonStyle(MBQuietButtonStyle())
            #endif
        }
    }

    @ViewBuilder private var action: some View {
        if ent.isPlus {
            Button("Manage") { Task { await ent.manageSubscription() } }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
        } else {
            Button("See plans") { ent.paywall = PaywallRequest(title: "Magnate Pro", feature: nil) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
        }
    }

    private var passLine: String {
        SeasonModel.shared.premiumClaimable(plus: ent.isPlus, founder: ent.isFounder) ? "Season Pass premium track: open" : "Season Pass premium track: not included"
    }

    #if DEBUG
    private func cycleDebugPlan() {
        let all = Entitlements.DebugMode.allCases
        let next: Int = ((all.firstIndex(of: ent.debugMode) ?? 0) + 1) % all.count
        ent.setDebug(all[next])
    }
    #endif
}
