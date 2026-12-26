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
        var whole = exact.map { Int(saturating: $0.rounded(.down)) }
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
        let counts = allocateUnits(Int(saturating: units.rounded()), weights: weights)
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

    static let dayKey = "itemDays"
    static let dayWindow = 7

    static func recordDay(_ s: inout GameState, companyIndex i: Int, _ bd: Trade, units: Double, week: Int, day: Int, _ w: World) {
        let co = s.companies[i]
        let stamp = (week + (day < GameCalendar.slot(ofCompany: co.id) ? 1 : 0)) * 7 + day
        let hidden = hiddenIDs(co)
        let list = items(co, bd).filter { !hidden.contains($0.id) }
        let n = Int(saturating: units.rounded())
        var counts = Array(repeating: 0, count: list.count)
        if n > 0, !list.isEmpty {
            let market = marketTicket(co, bd, w)
            let sh = shape(co, bd, w)
            let weights = list.map { max(0, $0.unitShare * demandMultiplier(priceRatio: $0.effectiveMultiplier, shape: sh)) }
            let total = weights.reduce(0, +)
            if total > 0, n <= 400 {
                var h = HashedRandom("\(s.seed):itemday:\(co.id):\(stamp)")
                for _ in 0..<n {
                    var x = h.next() * total
                    var k = 0
                    while k < weights.count - 1 { x -= weights[k]; if x > 0 { k += 1 } else { break } }
                    counts[k] += 1
                }
            } else {
                counts = allocateUnits(n, weights: weights)
            }
            var day: [String: JSONValue] = [:]
            for (k, item) in list.enumerated() where counts[k] > 0 {
                let price = CentRounding.cents(market * item.ratio * item.effectiveMultiplier)
                day[item.id] = .object(["u": .number(Double(counts[k])), "r": .number(CentRounding.cents(Double(counts[k]) * price))])
            }
            store(&s, i, stamp: stamp, day: day)
        } else {
            store(&s, i, stamp: stamp, day: [:])
        }
    }

    private static func store(_ s: inout GameState, _ i: Int, stamp: Int, day: [String: JSONValue]) {
        var rows = s.companies[i].value(dayKey).array.filter { $0["s"].int != stamp && $0["s"].int > stamp - dayWindow }
        rows.append(.object(["s": .number(Double(stamp)), "i": .object(day)]))
        s.companies[i].set(dayKey, .array(rows))
    }

    public struct SoldItem: Equatable, Sendable {
        public var name: String
        public var units: Int
        public var revenue: Double
    }

    public static func soldOn(_ co: Company, _ bd: Trade, week: Int, day: Int) -> [SoldItem] {
        let stamp = week * 7 + day
        guard let row = co.value(dayKey).array.first(where: { $0["s"].int == stamp }) else { return [] }
        let names = Dictionary(items(co, bd).map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        return row["i"].object.compactMap { (id: String, sale: JSONValue) -> SoldItem? in
            let units = sale["u"].int
            guard units > 0 else { return nil }
            return SoldItem(name: names[id] ?? id, units: units, revenue: sale["r"].double)
        }.sorted { $0.revenue != $1.revenue ? $0.revenue > $1.revenue : $0.name < $1.name }
    }

    public static func recentSale(_ co: Company, itemID: String) -> (units: Int, revenue: Double, counted: Bool) {
        let rows = co.value(dayKey).array
        guard !rows.isEmpty else {
            let w = lastWeekSale(co, itemID: itemID)
            return (w.units, w.revenue, false)
        }
        var u = 0.0, r = 0.0
        for row in rows { u += row["i"][itemID]["u"].double; r += row["i"][itemID]["r"].double }
        return (Int(u), r, true)
    }
}
