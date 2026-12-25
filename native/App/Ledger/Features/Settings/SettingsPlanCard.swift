import SwiftUI

struct SettingsPlanCard: View {
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases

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
                SettingsRow(title: "Restore purchases") {
                    Button("Restore") { Task { await purchases.restore() } }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .disabled(purchases.isBusy)
                        .accessibilityIdentifier("settings-restore")
                }
                if let notice = purchases.notice {
                    Text(([notice.title] + notice.lines).joined(separator: ". ")).mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, MB.Space.s)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            #if DEBUG
            Button("Debug plan: " + ent.debugMode.rawValue) { cycleDebugPlan() }
                .buttonStyle(MBQuietButtonStyle())
            #endif
        }
    }

    @ViewBuilder private var action: some View {
        HStack(spacing: MB.Space.s) {
            if ent.isPlus {
                Button("Manage") { Task { await ent.manageSubscription() } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("settings-manage-plan")
            }
            Button("See plans") { ent.paywall = PaywallRequest(title: "Magnate plans", feature: nil) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("settings-see-plans")
        }
    }

    private var passLine: String {
        SeasonModel.shared.premiumClaimable(plus: ent.hasPlusPerks, founder: ent.isFounder) ? "Season Pass premium track: open" : "Season Pass premium track: not included"
    }

    #if DEBUG
    private func cycleDebugPlan() {
        let all = Entitlements.DebugMode.allCases
        let next: Int = ((all.firstIndex(of: ent.debugMode) ?? 0) + 1) % all.count
        ent.setDebug(all[next])
    }
    #endif
}
