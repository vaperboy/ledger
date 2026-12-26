import Foundation
import GameCore
import Simulation

struct RewardClaim: Equatable {
    let id: String
    let title: String
    let xp: Int
    let gold: Int
    let item: Unlockable?

    static func == (a: RewardClaim, b: RewardClaim) -> Bool {
        a.id == b.id && a.title == b.title && a.xp == b.xp && a.gold == b.gold && a.item?.title == b.item?.title
    }
}

extension GameStore {
    func payOwedXP() {
        let owed: Int = SeasonModel.shared.owedXP
        guard owed > 0, !isAdvancing, engine != nil else { return }
        act { (e: inout GameEngine) in e.update { s, _, _ in PlayerLevel.award(&s, owed) } }
        SeasonModel.shared.settle(xp: owed)
    }

    func syncMissions() {
        payOwedXP()
        guard let e = engine else { return }
        var probe: GameEngine = e
        probe.syncMissions()
        let missionsSame: Bool = probe.state.rest[PlayMissions.storeKey] == e.state.rest[PlayMissions.storeKey]
        let stepsSame: Bool = probe.state.rest[FirstSteps.storeKey] == e.state.rest[FirstSteps.storeKey]
        guard !(missionsSame && stepsSame) else { return }
        commit(probe)
        payFirstStepGold(since: e.state)
    }

    func payFirstStepGold(since before: GameState) {
        guard let now = engine?.state else { return }
        for step in FirstSteps.goldNewlyPaid(from: before, to: now) { receiveFirstStepGold(step, step.gold) }
    }

    private func receiveFirstStepGold(_ step: FirstSteps.Step, _ gold: Int) {
        firstStepGoldWatch?(step)
        StoreSession.shared.receiveMission(id: "first-" + step.rawValue, period: "first", gold: gold)
    }

    var missionsReady: [PlayMissions.Entry] { engine?.missionsReady ?? [] }

    func missionEntries(_ p: PlayMissions.Period) -> [PlayMissions.Entry] { engine?.missionEntries(p) ?? [] }

    var openGoalClaims: [GoalClaims.Claimable] { engine?.claimableGoals ?? [] }

    @discardableResult
    func claimMission(_ e: PlayMissions.Entry) -> RewardClaim? {
        guard case .claimed(_, let xp, let gold)? = act({ (x: inout GameEngine) -> PlayMissions.Result in x.claimMission(e.period, id: e.missionID) }) else { return nil }
        let period: String = e.period.rawValue + ":" + String(TrustedClock.today() / e.period.days)
        if gold > 0 { StoreSession.shared.receiveMission(id: e.missionID, period: period, gold: gold) }
        return RewardClaim(id: e.id, title: e.title, xp: xp, gold: gold, item: nil)
    }

    @discardableResult
    func claimGoal(id: String) -> RewardClaim? {
        guard case .claimed(let title, let reward)? = act({ $0.claimGoal(id: id) }) else { return nil }
        let prize: Unlockable = Unlockable.goalReward(reward)
        var item: Unlockable?
        if case .reward = prize { item = prize }
        return RewardClaim(id: "ladder:" + id, title: title, xp: PlayerLevel.ladderXP, gold: 0, item: item)
    }

    @discardableResult
    func claimFirstStep(_ step: FirstSteps.Step) -> RewardClaim? {
        guard case .claimed(_, let title, let xp, let gold)? = act({ (x: inout GameEngine) -> FirstSteps.Result in x.claimFirstStep(step) }) else { return nil }
        if gold > 0 { receiveFirstStepGold(step, gold) }
        return RewardClaim(id: "first:" + step.rawValue, title: title, xp: xp, gold: gold, item: nil)
    }

    func openFirstStep(_ step: FirstSteps.Step) {
        if let link = step.link { openLadderLink(link) }
    }

    func runFirstStep(_ step: FirstSteps.Step) {
        guard step.link == nil else { return openFirstStep(step) }
        guard !isDayTurning, !isAdvancing, !nextDayShut else { return }
        if let hold = dayHold { pointAt(hold) } else { nextDay() }
    }
}
