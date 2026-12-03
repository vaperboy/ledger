import SwiftUI
import GameCore
import Simulation

struct LuxuryGateView: View {
    enum Phase { case waiting, sealed, leaving }

    @Environment(GameStore.self) var store
    var onOpened: () -> Void
    @State private var phase: Phase = .waiting
    @State private var shakes = 0

    var body: some View {
        if let e = store.engine {
            let declined: Bool = { if case .declined = e.luxuryGate { return true } else { return false } }()
            VStack {
                Spacer(minLength: MB.Space.xl)
                card(e, declined: declined)
                    .scaleEffect(phase == .leaving ? 1.06 : 1)
                    .opacity(phase == .leaving ? 0 : 1)
                Spacer(minLength: MB.Space.xxl)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                LuxuryShowroom(onOpen: { (_: String) in })
                    .overlay { Rectangle().fill(Color.clear).mbGlass(Rectangle(), tint: MB.glassTop, strong: true) }
                    .opacity(phase == .leaving ? 0 : 0.55)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .clipped()
            }
        }
    }

    private func card(_ e: GameEngine, declined: Bool) -> some View {
        VStack(spacing: MB.Space.m) {
            if declined {
                MBStatusPill(text: "Not this time", state: .closed).transition(.mbCard)
            }
            MBAppIcon(app: .luxury, size: 60)
            Text("By application only").mbText(.momentTitle).multilineTextAlignment(.center)
            Text(message(declined)).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            action(e)
        }
        .padding(MB.Space.l)
        .frame(width: 300)
        .mbGlassCard()
        .overlay(alignment: .bottom) {
            MBSeal(text: "Member", feel: nil, cue: nil)
                .mbSealLand(phase != .waiting)
                .offset(y: 14)
        }
        .mbShake(shakes)
        .animation(MBMotion.enter, value: declined)
        .accessibilityIdentifier("luxury-gate")
    }

    private func message(_ declined: Bool) -> String {
        declined
            ? "Thank you for your interest. We are unable to offer you access at this time."
            : "Our collection of cars, jets, yachts, homes, watches and art is shown to approved members. Send your application to be considered."
    }

    @ViewBuilder private func action(_ e: GameEngine) -> some View {
        if e.luxuryGateCanApply {
            Button(e.luxuryGate == .notApplied ? "Apply for access" : "Apply again", action: apply)
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("luxury-apply")
        } else {
            Text("You may apply again next week.").mbText(.caption, color: MB.inkFaint)
        }
    }

    private func apply() {
        let g = store.act { $0.applyForLuxuryAccess() }
        if g == .accepted {
            phase = .sealed
            withAnimation(MBMotion.exit.delay(0.9), completionCriteria: .logicallyComplete) {
                phase = .leaving
            } completion: {
                onOpened()
            }
        } else {
            shakes += 1
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
        }
    }
}
