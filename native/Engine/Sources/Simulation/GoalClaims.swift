import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events

public enum GoalClaims {
    public struct Claimable: Equatable, Sendable, Identifiable {
        public var goalID: String
        public var title: String
        public var reward: String
        public var id: String { "ladder:" + goalID }
    }

    public enum Result: Equatable, Sendable {
        case claimed(title: String, reward: String)
        case notReady
    }

    public static func claimable(_ s: GameState) -> [Claimable] {
        (PlayerGoals.ladder(s) ?? []).filter { (g: PlayerGoals.LadderGoal) -> Bool in g.unclaimed }
            .map { (g: PlayerGoals.LadderGoal) -> Claimable in Claimable(goalID: g.id, title: g.title, reward: g.reward) }
    }

    @discardableResult
    public static func claim(_ s: inout GameState, id: String, currency cur: Currency) -> Result {
        guard let g = PlayerGoals.ladder(s)?.first(where: { (x: PlayerGoals.LadderGoal) -> Bool in x.id == id }), g.unclaimed else { return .notReady }
        var root: JSONValue = s.rest["ldr"] ?? .object([:])
        var done: JSONValue = root["done"]
        var entry: JSONValue = done[id]
        entry["u"] = .number(0)
        done[id] = entry
        root["done"] = done
        s.rest["ldr"] = root
        let line: String = PlayerGoals.ladderReward(&s, id, cur)
        if !line.isEmpty { s.note(line, tone: "good") }
        return .claimed(title: g.title, reward: g.reward)
    }
}

public extension GameEngine {
    var claimableGoals: [GoalClaims.Claimable] { GoalClaims.claimable(state) }

    @discardableResult
    mutating func claimGoal(id: String) -> GoalClaims.Result {
        var r: GoalClaims.Result = .notReady
        update { s, _, ctx in
            r = GoalClaims.claim(&s, id: id, currency: ctx.homeCurrency(s))
        }
        return r
    }
}

public extension GameEngine {
    var trophyProgress: [String: Trophies.Progress] { Trophies.progress(state, data: data, context: context) }
}
