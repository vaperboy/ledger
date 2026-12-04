import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum GroupDeals {
    static func writeGroup(_ s: inout GameState, _ id: String, _ g: JSONValue) {
        guard s.rest[StateKey.rivalGroups] != nil else { return }
        s.rest[StateKey.rivalGroups]!["g"][id] = g
    }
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

    @discardableResult
    public static func sellToGroup(_ s: inout GameState, companyIndex i: Int, groupID: String, price: Double, data: GameData, context fc: FinanceContext) -> Bool {
        guard GroupStakes.group(s, id: groupID) != nil, s.companies[i].status.isLive else { return false }
        let co = s.companies[i]
        guard let g = GroupStakes.group(s, id: groupID), CompanySale.complete(&s, companyIndex: i, buyer: g["name"].string, price: price, data: data, context: fc) != nil else { return false }
        RivalGroups.completeSale(&s, groupID: groupID, company: co, price: price, data: data)
        return true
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
    public static func buyStake(_ s: inout GameState, groupID: String, fraction: Double, multiplier: Double, chance: Double, context fc: FinanceContext) -> BuyStakeResult {
        guard let g = GroupStakes.group(s, id: groupID) else { return .noGroup }
        let price = stakePrice(value: GroupStakes.value(of: g, s), fraction: fraction, multiplier: multiplier)
        if !s.random.chance(chance) { s.note("Another bidder won the stake in \(g["name"].string).", tone: "n"); return .outbid }
        if Payments.liquid(s) < price { s.note("You could not raise \(Int(price)) in time.", tone: "bad"); return .couldNotPay(price) }
        Payments.playerPays(&s, price, label: "Stake in \(g["name"].string)")
        s.rest["st27"] = .array((s.rest["st27"]?.array ?? []) + [.object(["g": .string(groupID), "pct": .number(fraction), "cost": .number(price), "w": .number(Double(s.week))])])
        s.note("You now own \(Int(saturating: (fraction * 100).rounded()))% of \(g["name"].string).", tone: "good")
        return .bought(price)
    }
}
