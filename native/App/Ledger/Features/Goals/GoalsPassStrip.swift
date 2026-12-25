import SwiftUI
import GameCore
import Simulation

struct GoalsPassStrip: View {
    let pass: PassStripSummary
    let open: () -> Void
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.m) {
                    if let item = Unlockable(itemID: pass.nextItemID) {
                        RewardPicture(item: item, size: 72)
                    } else {
                        MBIconView(.crown, size: 32, color: MB.brass).frame(width: 72, height: 72)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Battle Pass").mbText(.cardTitle)
                        Text(passLine).mbText(.caption, color: MB.inkSoft).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                        if !pass.nextTitle.isEmpty {
                            Text("Next: " + pass.nextTitle).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: MB.Space.s)
                    if pass.open > 0 { MBStatusPill(text: pass.open == 1 ? "1 ready" : "\(pass.open) ready", state: .live) }
                    MBIconView(.chevron, size: 14, color: MB.inkSoft)
                }
                if !pass.complete { MBProgressBar(fraction: pass.tierProgress, tint: MB.brass, height: 8) }
            }
            .animation(MBMotion.roll, value: pass.tier)
            .padding(MB.Space.l)
            .background {
                let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
                let glow: Color = palette.ink(MB.brassHi, accent)
                ZStack {
                    shape.fill(palette.surface)
                    shape.fill(LinearGradient(colors: [glow.opacity(0.4), glow.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    shape.strokeBorder(glow.opacity(0.6), lineWidth: MB.Stroke.rim)
                }
            }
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
