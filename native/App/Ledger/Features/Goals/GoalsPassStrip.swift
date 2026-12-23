import SwiftUI
import GameCore
import Simulation

struct GoalsPassStrip: View {
    let pass: PassStripSummary
    let open: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.m) {
                    GoalLeadWell(icon: .crown, color: MB.brass).frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Season pass").mbText(.name)
                        Text(passLine).mbText(.caption, color: MB.inkSoft).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: MB.Space.s)
                    if pass.open > 0 { MBStatusPill(text: pass.open == 1 ? "1 ready" : "\(pass.open) ready", state: .live) }
                    MBIconView(.chevron, size: 14, color: MB.inkFaint)
                }
                if !pass.complete { MBProgressBar(fraction: pass.tierProgress, tint: MB.brass, height: 4) }
            }
            .animation(MBMotion.roll, value: pass.tier)
            .mbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the Season tab")
        .accessibilityIdentifier("goals-pass")
    }

    private var passLine: String {
        let tier: String = pass.complete ? "All \(SeasonPass.tierCount) tiers reached" : "Tier \(pass.tier) of \(SeasonPass.tierCount)"
        return tier + " \u{00B7} " + (pass.daysLeft == 1 ? "1 day left" : "\(pass.daysLeft) days left")
    }
}
