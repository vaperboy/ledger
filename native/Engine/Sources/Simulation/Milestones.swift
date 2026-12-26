import Foundation
import GameCore
import Countries
import Businesses
import Events

public struct MilestoneProgress: Equatable, Sendable {
    public struct Reached: Equatable, Sendable { public var amount: Double; public var day: Int }
    public var reached: [Reached]
    public var next: Double
    public var bestWeek: Double
    public var bestWeekProfit: Double = 0
}

public enum Milestones {
    static func base(_ i: Int) -> Double { [1.0, 2.5, 5.0][i % 3] * 100_000 * pow(10, Double(i / 3)) }

    static func isTrophyMark(_ i: Int) -> Bool { Trophies.netWorthMarks.contains(base(i)) }

    static func threshold(_ i: Int, _ cur: Currency) -> Double { Trophies.netWorthMark(base(i), cur) }

    static func check(_ s: inout GameState, data: GameData, currency cur: Currency, weekClosed: Bool) {
        let firstCheck = s.rest["miles"] == nil && s.rest[StateKey.startingStory] != nil
        let startMoney: Double = firstCheck ? (s.rest[StateKey.startingStory]?["own"].double ?? 0) : 0
        let nw = Valuation.netWorth(s, trades: data.catalog, forGoals: true).total
        let reach = max(nw, startMoney)
        var m = s.rest["miles"] ?? .object(["w": .number(nw), "t": .number(1)])
        if m["t"].isNull {
            m["old"] = .number(Double(m["r"].array.count))
            m["t"] = .number(1)
        }
        let today = s.week * 7 + s.day
        var reached: [JSONValue] = m["r"].array
        var top = -1
        var i = reached.count
        while i < 80, threshold(i, cur) <= reach { reached.append(.number(Double(today))); top = i; i += 1 }
        if top >= 0 {
            m["r"] = .array(reached)
            if !firstCheck, !isTrophyMark(top) { Celebrations.add(&s, kind: "milestone", title: "Net worth passed \(cur.amount(threshold(top, cur)))", detail: "Reached on day \(today + 1) of your game", art: "milestone.networth", tier: 2) }
        }
        if weekClosed {
            let gain = nw - m["w"].double
            m["w"] = .number(nw)
            if gain > m["bw"].double { m["bw"] = .number(gain) }
            let profit = Reports.stored(s, .week).last?.group.pnl.netProfit ?? 0
            if profit > m["bp"].double { m["bp"] = .number(profit) }
        }
        s.rest["miles"] = m
    }
}

public extension GameEngine {
    var milestoneProgress: MilestoneProgress {
        let m = state.rest["miles"] ?? .null
        let cur = homeCurrency
        let r: [JSONValue] = m["r"].array
        let old: Int = m["t"].isNull ? r.count : m["old"].int
        let reached = r.enumerated().map { (i: Int, v: JSONValue) -> MilestoneProgress.Reached in
            MilestoneProgress.Reached(amount: i < old ? cur.scaledPrice(Milestones.base(i)) : Milestones.threshold(i, cur), day: v.int)
        }
        return MilestoneProgress(reached: reached, next: Milestones.threshold(r.count, cur), bestWeek: m["bw"].double,
                                 bestWeekProfit: max(m["bp"].double, Reports.stored(state, .week).map(\.group.pnl.netProfit).max() ?? 0))
    }

    internal mutating func checkMilestones(weekClosed: Bool) {
        update { s, d, ctx in Milestones.check(&s, data: d, currency: ctx.homeCurrency(s), weekClosed: weekClosed) }
    }
}
