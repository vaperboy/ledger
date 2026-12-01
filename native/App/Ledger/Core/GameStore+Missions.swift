import Foundation
import GameCore
import Simulation

struct RewardClaim: Equatable {
    let id: String
    let title: String
    let xp: Int
    let cash: Double
    let gold: Int
    let item: Unlockable?

    static func == (a: RewardClaim, b: RewardClaim) -> Bool {
        a.id == b.id && a.title == b.title && a.xp == b.xp && a.cash == b.cash && a.gold == b.gold && a.item?.title == b.item?.title
    }
}

// Missions on the phone: draw and progress through the engine, claims here so gold reaches the wallet.
extension GameStore {
    /// Draws missions that are due and moves their progress. Saves only when something changed.
    func syncMissions() {
        guard let e = engine else { return }
        var probe: GameEngine = e
        probe.syncMissions()
        let changed: Bool = probe.state.rest[PlayMissions.storeKey] != e.state.rest[PlayMissions.storeKey] || probe.state.rest["dy59"] != e.state.rest["dy59"]
        guard changed else { return }
        commit(probe)
    }

    var missionsReady: [PlayMissions.Entry] { engine?.missionsReady ?? [] }

    func missionEntries(_ p: PlayMissions.Period) -> [PlayMissions.Entry] { engine?.missionEntries(p) ?? [] }

    /// Goal rewards that wait for a tap, without the retired single daily goal.
    var openGoalClaims: [GoalClaims.Claimable] { claimableGoals.filter { (c: GoalClaims.Claimable) -> Bool in c.kind != .daily } }

    var rewardsReadyCount: Int { missionsReady.count + openGoalClaims.count }

    private func payMission(_ e: PlayMissions.Entry) -> (xp: Int, cash: Double, gold: Int)? {
        guard case .claimed(_, let xp, let cash, let gold)? = act({ (x: inout GameEngine) -> PlayMissions.Result in x.claimMission(e.period, id: e.missionID) }) else { return nil }
        // The period key names the set the mission came from, so the server pays each mission once.
        let period: String = e.period.rawValue + ":" + String(TrustedClock.today() / e.period.days)
        if gold > 0 { StoreSession.shared.receiveMission(id: e.missionID, period: period, gold: gold) }
        return (xp, cash, gold)
    }

    @discardableResult
    func claimMission(_ e: PlayMissions.Entry) -> RewardClaim? {
        guard let got = payMission(e) else { return nil }
        return RewardClaim(id: e.id, title: e.title, xp: got.xp, cash: got.cash, gold: got.gold, item: nil)
    }

    @discardableResult
    func claimGoal(_ kind: GoalClaims.Kind, id: String) -> RewardClaim? {
        guard case .claimed(let title, let reward, let cash)? = act({ $0.claimGoal(kind: kind, id: id) }) else { return nil }
        let prize: Unlockable = Unlockable.goalReward(reward)
        var item: Unlockable?
        if case .reward = prize { item = prize }
        return RewardClaim(id: kind.rawValue + ":" + id, title: title, xp: 0, cash: cash, gold: 0, item: item)
    }

    /// Claims everything that is ready: missions first, then goal rewards.
    func claimAllRewards() -> [RewardClaim] {
        var out: [RewardClaim] = []
        for e in missionsReady { if let c = claimMission(e) { out.append(c) } }
        for c in openGoalClaims { if let r = claimGoal(c.kind, id: c.goalID) { out.append(r) } }
        return out
    }
}
