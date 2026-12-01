import SwiftUI
import GameCore
import Simulation

struct HomeGoalPick: ScreenSummary {
    var next: GoalsFeed.Next?
}

struct HomeGoalCards: View {
    @Environment(GameStore.self) var store
    @State private var holding: Int?
    @State private var leaving = false
    @State private var frame: CGRect = .zero

    var body: some View {
        let pick: HomeGoalPick? = store.summary("homegoal") { (e: GameEngine) -> HomeGoalPick in
            let claims: [GoalClaims.Claimable] = e.claimableGoals(now: Date()).filter { (c: GoalClaims.Claimable) -> Bool in c.kind != .daily }
            let missions: [PlayMissions.Entry] = PlayMissions.Period.allCases.flatMap { (p: PlayMissions.Period) -> [PlayMissions.Entry] in e.missionEntries(p) }
            return HomeGoalPick(next: GoalsFeed.next(e, missions: missions, claims: claims))
        }
        let waiting: Int? = (pick?.next?.ready ?? false) ? pick?.next?.count : nil
        Group {
            if leaving {
                EmptyView()
            } else if let count = holding ?? waiting {
                HomeRewardsCard(count: count, onClaim: claim)
                    .onGeometryChange(for: CGRect.self) { (p: GeometryProxy) -> CGRect in p.frame(in: .global) } action: { (r: CGRect) in frame = r }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if let next = pick?.next {
                HomeGoalCard(next: next)
            }
        }
        .animation(MBMotion.exit, value: leaving)
        .coachAnchor(.goalCard)
    }

    private func claim() {
        let claims: [RewardClaim] = store.claimAllRewards()
        let frames: [String: CGRect] = Dictionary(claims.map { (c: RewardClaim) -> (String, CGRect) in (c.id, frame) }, uniquingKeysWith: { (a: CGRect, _: CGRect) -> CGRect in a })
        ClaimCascade.play(claims, from: frames, pill: "home")
        holding = claims.count
        withAnimation(.easeOut(duration: 0.6)) { holding = 0 }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.9))
            leaving = true
            holding = nil
            try? await Task.sleep(for: .seconds(0.4))
            leaving = false
        }
    }
}

struct HomeRewardsCard: View {
    let count: Int
    let onClaim: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Rewards ready").mbText(.caption, color: MB.brassInk).fontWeight(.heavy)
                Text("\(count)").mbText(.heroFigure, color: MB.brassInk).monospacedDigit()
                    .contentTransition(.numericText(value: Double(count)))
                Button(action: onClaim) {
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbFeatureCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-goal")
    }
}

struct HomeGoalCard: View {
    @Environment(GameStore.self) var store
    let next: GoalsFeed.Next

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
        .accessibilityHint("Opens your goals")
        .accessibilityIdentifier("home-goal")
    }
}
