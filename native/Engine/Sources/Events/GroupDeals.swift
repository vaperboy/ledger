import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum GroupDeals {
    static func logMove(_ g: inout JSONValue, week: Int, _ text: String, country: String) {
        var mv = g["mv"].array
        mv.insert(.object(["w": .number(Double(week)), "t": .string(text), "cc": .string(country)]), at: 0)
        if mv.count > 10 { mv.removeLast(mv.count - 10) }
        g["mv"] = .array(mv)
    }
    static func pay(_ g: inout JSONValue, _ amount: Double) {
        g["cash"] = .number(g["cash"].double - jsRound(amount))
        if g["cash"].double < 0 { g["debt"] = .number(g["debt"].double - g["cash"].double); g["cash"] = 0 }
    }

    public struct Stake: Identifiable, Equatable {
        public var id: Int
        public var groupID: String, name: String
        public var ownership: Double, cost: Double, value: Double
        public var sinceWeek: Int
    }
    public static func stakes(_ s: GameState) -> [Stake] {
        (s.rest["st27"]?.array ?? []).enumerated().map { n, st in
            let g = GroupStakes.group(s, id: st["g"].string)
            return Stake(id: n, groupID: st["g"].string, name: g?["name"].string ?? "A group", ownership: st["pct"].double, cost: st["cost"].double,
                         value: g.map { GroupStakes.value(of: $0, s) * st["pct"].double } ?? 0, sinceWeek: st["w"].int)
        }
    }

    public enum BuyStakeResult: Equatable { case bought(Double), outbid, couldNotPay(Double), noGroup }

    @discardableResult
    public static func buyStake(_ s: inout GameState, groupID: String, fraction: Double, multiplier: Double, chance _: Double, context fc: FinanceContext) -> BuyStakeResult {
        guard let g = GroupStakes.group(s, id: groupID) else { return .noGroup }
        guard fraction.isFinite, multiplier.isFinite, multiplier >= stakeLowestMultiplier, multiplier <= stakeHighestMultiplier, fraction > 0, fraction <= 1 else { return .outbid }
        let price = stakePrice(value: GroupStakes.value(of: g, s), fraction: fraction, multiplier: multiplier)
        var roll = HashedRandom("\(s.seed):stake:\(groupID):\(s.week)")
        if roll.next() >= winChance(multiplier: multiplier) { s.note("Another bidder won the stake in \(g["name"].string).", tone: "n"); return .outbid }
        if Payments.liquid(s) < price { s.note("You could not raise \(Int(price)) in time.", tone: "bad"); return .couldNotPay(price) }
        Payments.playerPays(&s, price, label: "Stake in \(g["name"].string)")
        s.rest["st27"] = .array((s.rest["st27"]?.array ?? []) + [.object(["g": .string(groupID), "pct": .number(fraction), "cost": .number(price), "w": .number(Double(s.week))])])
        s.note("You now own \(Int(saturating: (fraction * 100).rounded()))% of \(g["name"].string).", tone: "good")
        return .bought(price)
    }
}
