import SwiftUI
import GameCore
import Simulation

struct GoalLine: Identifiable {
    var id: String
    var title: String
    var detail: String = ""
    var reward: String = ""
    var done: Bool = false
    var current: Bool = false
    var link: String = ""
    var claim: GoalClaims.Claimable? = nil
}

enum GoalsFeed {
    static func ladder(_ e: GameEngine, claims: [GoalClaims.Claimable]) -> [GoalLine] {
        guard let ladder = PlayerGoals.ladder(e.state) else { return [] }
        let now: String? = PlayerGoals.currentLadderGoal(e.state)?.id
        return ladder.map { (g: PlayerGoals.LadderGoal) -> GoalLine in
            GoalLine(id: rowID(g.id), title: g.title, detail: g.done ? g.pastTense : g.body, reward: g.reward, done: g.done,
                     current: g.id == now, link: g.done ? "" : g.link, claim: claims.first { (c: GoalClaims.Claimable) -> Bool in c.goalID == g.id })
        }
    }

    static func rowID(_ goalID: String) -> String { "ladder-" + goalID }

    static func claimTarget(missions: [PlayMissions.Entry], claims: [GoalClaims.Claimable]) -> (tab: GoalsTab, focus: String)? {
        let order: [(PlayMissions.Period, GoalsTab)] = [(.day, .daily), (.week, .weekly)]
        for (p, t) in order {
            if let m = missions.first(where: { (x: PlayMissions.Entry) -> Bool in x.period == p && x.ready }) { return (t, m.id) }
        }
        return claims.first.map { (c: GoalClaims.Claimable) -> (tab: GoalsTab, focus: String) in (GoalsTab.ladder, rowID(c.goalID)) }
    }
}
