import Foundation
import GameCore
import Finance
import PlayerMarket

extension SalesItems {
    static let soldKey = "itemSold"

    struct ItemSale: Equatable {
        var units: Int
        var revenue: Double
        var price: Double
    }

    static func allocateUnits(_ units: Int, weights: [Double]) -> [Int] {
        let total = weights.reduce(0, +)
        guard units > 0, total > 0 else { return weights.map { _ in 0 } }
        let exact = weights.map { Double(units) * $0 / total }
        var whole = exact.map { Int($0.rounded(.down)) }
        var left = units - whole.reduce(0, +)
        let order = exact.indices.sorted { (exact[$0] - Double(whole[$0]), -Double($0)) > (exact[$1] - Double(whole[$1]), -Double($1)) }
        for k in order where left > 0 { whole[k] += 1; left -= 1 }
        return whole
    }

    static func recordWeek(_ s: inout GameState, companyIndex i: Int, _ bd: Trade, units: Double, _ w: World) {
        let co = s.companies[i]
        let hidden = hiddenIDs(co)
        let list = items(co, bd).filter { !hidden.contains($0.id) }
        let market = marketTicket(co, bd, w)
        let sh = shape(co, bd, w)
        let weights = list.map { $0.unitShare * demandMultiplier(priceRatio: $0.effectiveMultiplier, shape: sh) }
        let counts = allocateUnits(Int(units.rounded()), weights: weights)
        var sold: [String: JSONValue] = [:]
        for (k, item) in list.enumerated() {
            let price = CentRounding.cents(market * item.ratio * item.effectiveMultiplier)
            sold[item.id] = .object(["u": .number(Double(counts[k])), "p": .number(price), "r": .number(CentRounding.cents(Double(counts[k]) * price))])
        }
        s.companies[i].set(soldKey, .object(["w": .number(Double(s.week)), "i": .object(sold)]))
    }

    static func lastWeekSale(_ co: Company, itemID: String) -> ItemSale {
        let entry = co.value(soldKey)["i"][itemID]
        return ItemSale(units: entry["u"].int, revenue: entry["r"].double, price: entry["p"].double)
    }
}
