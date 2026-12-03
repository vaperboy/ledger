import SwiftUI
import GameCore
import Simulation

struct GoalLine: Identifiable {
    var id: String
    var title: String
    var detail: String = ""
    var reward: String = ""
    var progress: Double? = nil
    var done: Bool = false
    var current: Bool = false
    var link: String = ""
    var claim: GoalClaims.Claimable? = nil
}

enum GoalsFeed {
    private static func claim(_ claims: [GoalClaims.Claimable], _ kind: GoalClaims.Kind, _ id: String) -> GoalClaims.Claimable? {
        claims.first { (c: GoalClaims.Claimable) -> Bool in c.kind == kind && c.goalID == id }
    }

    static func missions(_ e: GameEngine, claims: [GoalClaims.Claimable]) -> [GoalLine] {
        guard let ladder = PlayerGoals.ladder(e.state) else { return [] }
        let now: String? = PlayerGoals.currentLadderGoal(e.state)?.id
        var out: [GoalLine] = ladder.map { (g: PlayerGoals.LadderGoal) -> GoalLine in
            GoalLine(id: "ladder-" + g.id, title: g.title, detail: g.done ? g.pastTense : g.body, reward: g.reward, done: g.done,
                     current: g.id == now, link: g.done ? "" : g.link, claim: claim(claims, .ladder, g.id))
        }
        out += PlayerGoals.advancedGoals(e.state).map { (g: PlayerGoals.LadderGoal) -> GoalLine in
            GoalLine(id: "adv-" + g.id, title: g.title, detail: g.done ? g.pastTense : g.body, done: g.done, link: g.done ? "" : g.link)
        }
        return out
    }

    static func career(_ e: GameEngine, claims: [GoalClaims.Claimable]) -> (open: [GoalLine], finished: [String]) {
        let all: [Career.Goal] = Career.goals(e.state, data: e.data, currency: e.homeCurrency)
        let open: [GoalLine] = all.filter { (g: Career.Goal) -> Bool in !g.done || g.unclaimed }.map { (g: Career.Goal) -> GoalLine in
            GoalLine(id: "career-" + g.id, title: g.title, detail: g.horizon.label + " goal",
                     reward: g.reward, progress: g.done ? 1 : g.progress, done: g.done, link: g.done ? "" : g.link, claim: claim(claims, .career, g.id))
        }
        return (open, all.filter { (g: Career.Goal) -> Bool in g.done && !g.unclaimed }.map { (g: Career.Goal) -> String in g.title })
    }

    static func rowID(_ c: GoalClaims.Claimable) -> String {
        (c.kind == .career ? "career-" : "ladder-") + c.goalID
    }

    static func claimTarget(missions: [PlayMissions.Entry], claims: [GoalClaims.Claimable]) -> (tab: GoalsTab, focus: String)? {
        let order: [(PlayMissions.Period, GoalsTab)] = [(.day, .daily), (.week, .weekly), (.season, .season)]
        for (p, t) in order {
            if let m = missions.first(where: { (x: PlayMissions.Entry) -> Bool in x.period == p && x.ready }) { return (t, m.id) }
        }
        return claims.first.map { (c: GoalClaims.Claimable) -> (tab: GoalsTab, focus: String) in (GoalsTab.long, rowID(c)) }
    }
}
