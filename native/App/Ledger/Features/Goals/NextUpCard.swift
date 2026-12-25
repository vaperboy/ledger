import SwiftUI
import GameCore
import Simulation

enum NextUp: Equatable {
    case mission(MissionCardSummary)
    case goal(GoalLineSummary)
    case clear

    var id: String {
        switch self {
        case .mission(let m): return m.id
        case .goal(let l): return l.id
        case .clear: return "clear"
        }
    }

    static func pick(_ s: GoalsSummary, folded: [String: FoldedClaim]) -> NextUp {
        let missions: [MissionCardSummary] = (s.daily + s.weekly).filter { (m: MissionCardSummary) -> Bool in !m.claimed && folded[m.id] == nil }
        let lines: [GoalLineSummary] = s.ladder.filter { (l: GoalLineSummary) -> Bool in folded[l.id] == nil }
        if let m = missions.first(where: { (x: MissionCardSummary) -> Bool in x.ready }) { return .mission(m) }
        if let l = lines.first(where: { (x: GoalLineSummary) -> Bool in x.claim != nil }) { return .goal(l) }
        if let m = missions.filter({ (x: MissionCardSummary) -> Bool in !x.done }).max(by: { (a: MissionCardSummary, b: MissionCardSummary) -> Bool in a.fraction < b.fraction }) { return .mission(m) }
        if let l = lines.first(where: { (x: GoalLineSummary) -> Bool in x.current && !x.done }) { return .goal(l) }
        return .clear
    }
}

struct NextUpCard: View {
    @Environment(GameStore.self) var store
    let summary: GoalsSummary
    let folded: [String: FoldedClaim]
    let settle: (String, FoldedClaim, [String: CGRect]) -> Void
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        let next: NextUp = NextUp.pick(summary, folded: folded)
        let glow: Color = palette.ink(MB.brassHi, accent)
        ZStack {
            VStack(spacing: MB.Space.m) { content(next) }
                .frame(maxWidth: .infinity)
                .id(next.id)
                .transition(.asymmetric(insertion: .scale(scale: 0.85).combined(with: .opacity), removal: .opacity))
        }
        .frame(maxWidth: .infinity)
        .mbCard()
        .background {
            RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
                .fill(LinearGradient(colors: [glow.opacity(0.35), glow.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .animation(MBMotion.enter, value: next.id)
        .reportsGoalFrame(next.id)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("goals-next-up")
    }

    @ViewBuilder private func content(_ next: NextUp) -> some View {
        switch next {
        case .mission(let m):
            face(overline: m.ready ? "REWARD READY" : "NEXT UP", fraction: m.fraction, done: m.done,
                 prize: .missionPrize(xp: m.xp, gold: m.gold), title: m.title,
                 detail: m.ready ? "Done" : words(m),
                 reward: m.gold > 0 ? "+\(m.gold) gold and +\(m.xp) XP" : "+\(m.xp) XP")
            if m.ready {
                Button("Claim reward") { claim(m) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("goals-next-claim")
            }
        case .goal(let l):
            face(overline: l.claim == nil ? "NEXT UP" : "REWARD READY", fraction: 0, done: l.done,
                 prize: l.reward.isEmpty ? nil : Unlockable.goalReward(l.reward), title: l.title, detail: l.detail,
                 reward: l.reward.isEmpty ? "+\(PlayerLevel.ladderXP) XP" : l.reward + " and +\(PlayerLevel.ladderXP) XP")
            if let c = l.claim {
                Button("Claim reward") { claim(l, c) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("goals-next-claim")
            } else if !l.link.isEmpty {
                Button("Take me there") { _ = store.openLadderLink(l.link) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("goals-next-open")
            }
        case .clear:
            face(overline: "ALL CLEAR", fraction: 1, done: true, prize: nil,
                 title: summary.daily.isEmpty ? "Open your first company" : "Everything here is claimed",
                 detail: summary.daily.isEmpty ? "Missions start once a company is open." : "Fresh missions arrive with the new day.",
                 reward: summary.xpLine)
        }
    }

    @ViewBuilder private func face(overline: String, fraction: Double, done: Bool, prize: Unlockable?, title: String, detail: String, reward: String) -> some View {
        Text(overline).mbText(.overline, color: MB.brassHi)
        GoalRing(fraction: fraction, done: done, size: 132) {
            if let prize { RewardPicture(item: prize, size: 88) }
            else { MBIconView(done ? .check : .flag, size: 44, color: MB.brass) }
        }
        Text(title).mbText(.cardTitle).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        if !detail.isEmpty {
            Text(detail).mbText(.caption, color: MB.inkSoft).monospacedDigit().multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        if !reward.isEmpty {
            Text(reward).mbText(.name, color: MB.brass).monospacedDigit().multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func words(_ m: MissionCardSummary) -> String {
        MissionCardSummary.words(progress: m.progress, target: m.target, money: m.entry.money) { (v: Double) -> String in
            store.engine?.homeCurrency.amount(v) ?? Int(v).whole
        }
    }

    private func claim(_ m: MissionCardSummary) {
        guard let c = store.claimMission(m.entry) else { return }
        settle(m.id, FoldedClaim(claim: c, line: nil), [c.id: GoalFrameBox.frames[m.id] ?? .zero])
    }

    private func claim(_ l: GoalLineSummary, _ c: GoalClaims.Claimable) {
        guard let r = store.claimGoal(id: c.goalID) else { return }
        settle(l.id, FoldedClaim(claim: r, line: l), [r.id: GoalFrameBox.frames[l.id] ?? .zero])
    }
}
