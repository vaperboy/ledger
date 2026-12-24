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
                    if let item = Unlockable(itemID: pass.nextItemID) {
                        RewardPicture(item: item, size: 64)
                    } else {
                        MBIconView(.crown, size: 32, color: .white).frame(width: 64, height: 64)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Battle Pass").mbText(.name, color: .white)
                        Text(passLine).mbText(.caption, color: .white.opacity(0.85)).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                        if !pass.nextTitle.isEmpty {
                            Text("Next: " + pass.nextTitle).mbText(.caption, color: .white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: MB.Space.s)
                    if pass.open > 0 { MBStatusPill(text: pass.open == 1 ? "1 ready" : "\(pass.open) ready", state: .live, overPicture: true) }
                    MBIconView(.chevron, size: 14, color: .white)
                }
                if !pass.complete { MBProgressBar(fraction: pass.tierProgress, tint: SeasonColor.gold, height: 6) }
            }
            .animation(MBMotion.roll, value: pass.tier)
            .padding(MB.Space.l)
            .background(LinearGradient(colors: [SeasonColor.of(pass.seasonNumber), SeasonColor.of(pass.seasonNumber).opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the Battle Pass")
        .accessibilityIdentifier("goals-pass")
    }

    private var passLine: String {
        let tier: String = pass.complete ? "All \(SeasonPass.tierCount) tiers reached" : "Tier \(pass.tier) of \(SeasonPass.tierCount)"
        return tier + " \u{00B7} " + (pass.daysLeft == 1 ? "1 day left" : "\(pass.daysLeft) days left")
    }
}
