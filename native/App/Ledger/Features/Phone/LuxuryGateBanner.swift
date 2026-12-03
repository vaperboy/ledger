import SwiftUI
import GameCore
import Simulation

struct LuxuryGateBanner: View {
    @Environment(GameStore.self) var store
    @State private var shakes = 0

    var body: some View {
        if let e = store.engine, e.luxuryGate != .accepted {
            let declined: Bool = { if case .declined = e.luxuryGate { return true } else { return false } }()
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.m) {
                    MBAppIcon(app: .luxury, size: 40)
                    Text("By application only").mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    if declined { MBStatusPill(text: "Not this time", state: .closed) }
                }
                Text(message(declined)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                action(e)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .mbShake(shakes)
            .padding(.horizontal, MB.Space.page)
            .transition(.mbCard)
            .accessibilityIdentifier("luxury-gate")
        }
    }

    private func message(_ declined: Bool) -> String {
        declined
            ? "Thank you for your interest. We are unable to offer you access at this time."
            : "Browse the collection now. Buying is for approved members."
    }

    @ViewBuilder private func action(_ e: GameEngine) -> some View {
        if e.luxuryGateCanApply {
            Button(e.luxuryGate == .notApplied ? "Apply for access" : "Apply again", action: apply)
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("luxury-apply")
        } else {
            Text("You may apply again next week.").mbText(.caption, color: MB.inkFaint)
        }
    }

    private func apply() {
        var granted = false
        withAnimation(MBMotion.enter) { granted = store.act { $0.applyForLuxuryAccess() } == .accepted }
        if granted {
            MBHaptics.play(.rewardRise)
        } else {
            shakes += 1
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
        }
    }
}
