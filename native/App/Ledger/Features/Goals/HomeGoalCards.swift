import SwiftUI
import GameCore
import Simulation

struct HomeRewardsCard: View {
    let count: Int
    let onlySeason: Bool
    @Environment(GameStore.self) private var store
    @State private var holding: Int?
    @State private var frame: CGRect = .zero

    var body: some View {
        let shown: Int = holding ?? count
        HStack(alignment: .center, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Rewards ready").mbText(.caption, color: MB.brassInk).fontWeight(.heavy)
                Text("\(shown)").mbText(.heroFigure, color: MB.brassInk).monospacedDigit()
                    .contentTransition(.numericText(value: Double(shown)))
                Button(action: claim) {
                    HStack(spacing: MB.Space.xs) {
                        Text("Claim")
                        MBIconView(.chevron, size: 12, color: MB.brassPale)
                    }
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular, onGold: true))
                .accessibilityLabel("Claim \(count) rewards")
                .accessibilityIdentifier("home-claim")
            }
            Spacer(minLength: 0)
            MBArt(.file("reward.gold.55"), contentMode: .fit).frame(width: 72, height: 72)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .mbFeatureCard()
        .onGeometryChange(for: CGRect.self) { (p: GeometryProxy) -> CGRect in p.frame(in: .global) } action: { (r: CGRect) in frame = r }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-rewards")
    }

    private func claim() {
        if onlySeason {
            MBHaptics.play(.tick)
            store.openSeasonPass()
            return
        }
        let claims: [RewardClaim] = store.claimAllRewards()
        let frames: [String: CGRect] = Dictionary(claims.map { (c: RewardClaim) -> (String, CGRect) in (c.id, frame) }, uniquingKeysWith: { (a: CGRect, _: CGRect) -> CGRect in a })
        ClaimCascade.play(claims, from: frames, pill: "home")
        holding = claims.count
        withAnimation(MBMotion.timed(.easeOut, 0.6)) { holding = 0 }
    }
}

struct HomeGoalCard: View {
    @Environment(GameStore.self) var store
    let next: GoalCardSummary

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            store.openGoals(tab: next.tab, focus: next.focus)
        } label: {
            HStack(spacing: MB.Space.m) {
                MBRingGauge(value: next.fraction, label: "Goal", tone: .brass, size: .s28)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(next.label).mbText(.caption, color: MB.inkFaint)
                    Text(next.title.tidyMoney).mbText(.name).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .id(next.title)
            .transition(.asymmetric(insertion: .offset(y: 12).combined(with: .opacity), removal: .offset(y: -12).combined(with: .opacity)))
            .frame(minHeight: 28)
            .mbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .animation(MBMotion.enter, value: next.title)
        .accessibilityElement(children: .combine)
        .coachAnchor(.goalCard)
        .accessibilityHint("Opens your goals")
        .accessibilityIdentifier("home-goal")
    }
}
