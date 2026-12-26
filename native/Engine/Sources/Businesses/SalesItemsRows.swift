import Foundation
import GameCore
import Countries
import Finance

public struct SalesItem: Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var isService: Bool
    public var price: Double
    public var marketPrice: Double
    public var discountPercent: Double
    public var discountWeeksLeft: Int
    public var weeklyUnits: Double
    public var weeklyRevenue: Double
    public var weeklyPrice: Double = 0
    public var recentUnits: Double = 0
    public var recentRevenue: Double = 0
    public var demandChange: Double
    public var revenueWeight: Double
    public var priceSetter: SalesItems.PriceSetter = .owner
    public var priceFloor: Double = SalesItems.priceFloor
    public var priceCeiling: Double = SalesItems.priceCeiling
    public var minPrice: Double { marketPrice * priceFloor }
    public var maxPrice: Double { marketPrice * priceCeiling }
}

public struct ItemForecast: Equatable, Sendable {
    public var units: Double
    public var revenue: Double
    public var profitChange: Double
    public var demandChange: Double
    public var marketPosition: Double = 0
}

public extension SalesItems {
    static func rows(_ s: GameState, companyID: Int, data: GameData) -> [SalesItem] {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return [] }
        let w = World(state: s, data: data)
        let list = items(co, bd), mt = marketTicket(co, bd, w)
        let sh = shape(co, bd, w)
        let setter = priceSetter(s, co)
        let top = ceiling(for: bd)
        return list.map { it in
            let dm = demandMultiplier(priceRatio: it.effectiveMultiplier, shape: sh)
            let sale = lastWeekSale(co, itemID: it.id)
            let market = mt * it.ratio
            let recent = recentSale(co, itemID: it.id)
            return SalesItem(id: it.id, name: it.name, isService: it.isService, price: market * it.priceMultiplier, marketPrice: market,
                             discountPercent: it.discountPercent, discountWeeksLeft: it.discountWeeks, weeklyUnits: Double(sale.units),
                             weeklyRevenue: sale.revenue, weeklyPrice: sale.price, recentUnits: Double(recent.units), recentRevenue: recent.revenue, demandChange: dm - 1, revenueWeight: it.revenueWeight, priceSetter: setter,
                             priceFloor: priceFloor, priceCeiling: top)
        }
    }

    static func listed(_ s: GameState, companyID: Int, data: GameData) -> [SalesItem] {
        guard let co = s.company(companyID) else { return [] }
        let hidden = hiddenIDs(co)
        return rows(s, companyID: companyID, data: data).filter { !hidden.contains($0.id) }
    }

    static func topSellers(_ s: GameState, companyID: Int, limit: Int, data: GameData) -> [SalesItem] {
        let order: (SalesItem, SalesItem) -> Bool = { a, b in
            if a.recentRevenue != b.recentRevenue { return a.recentRevenue > b.recentRevenue }
            if a.recentUnits != b.recentUnits { return a.recentUnits > b.recentUnits }
            return a.name < b.name
        }
        var rows = listed(s, companyID: companyID, data: data)
        if let co = s.company(companyID), rows.allSatisfy({ $0.recentUnits == 0 }), co.lastWeek.units > 0 {
            let counts = allocateUnits(Int(saturating: co.lastWeek.units.rounded()), weights: rows.map { max(0, $0.revenueWeight) })
            for k in rows.indices { rows[k].recentUnits = Double(counts[k]); rows[k].recentRevenue = Double(counts[k]) * rows[k].price }
        }
        return Array(rows.sorted(by: order).prefix(limit))
    }

    static func forecast(_ s: GameState, companyID: Int, itemID: String, price: Double, discountPercent: Double, data: GameData) -> ItemForecast {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], let it = items(co, bd).first(where: { $0.id == itemID }) else {
            return ItemForecast(units: 0, revenue: 0, profitChange: 0, demandChange: 0)
        }
        let w = World(state: s, data: data)
        let market = marketTicket(co, bd, w) * it.ratio
        let newMult = market > 0 ? clamp(max(0, price) / market, range(for: bd).lowerBound, range(for: bd).upperBound) : 1
        let mult = newMult * (1 - clamp(discountPercent, 0, 90) / 100)
        let gNow = max(1e-9, demandFactor(co, bd, w)), sh = shape(co, bd, w)
        let dmNow = demandMultiplier(priceRatio: it.effectiveMultiplier, shape: sh), dmNew = demandMultiplier(priceRatio: mult, shape: sh)
        let atMarket = baseUnits(co, bd, w)
        let gNew = gNow - it.unitShare * dmNow + it.unitShare * dmNew
        let cap = co.lastWeek.capacity
        func servedShare(_ g: Double) -> Double { cap > 0 && atMarket * g > cap ? cap / (atMarket * g) : 1 }
        let unitsNew = atMarket * it.unitShare * dmNew * servedShare(gNew)
        let unitsNow = atMarket * it.unitShare * dmNow * servedShare(gNow)
        let cost = market * (co.type == UsedCarDealer.tradeID ? (UsedCarDealer.costRatio(s, co) ?? bd.costOfSales) : bd.costOfSales) * LocalGoods.itemCostFactor(co, bd, it)
        let revNew = unitsNew * market * mult, revNow = unitsNow * market * it.effectiveMultiplier
        return ItemForecast(units: unitsNew, revenue: revNew, profitChange: (revNew - unitsNew * cost) - (revNow - unitsNow * cost), demandChange: dmNew - 1,
                            marketPosition: position(priceRatio: mult, shape: sh))
    }

    static func mutate(_ s: inout GameState, companyID: Int, data: GameData, _ body: (inout [Item]) -> Void) {
        guard let i = s.companyIndex(companyID), let bd = data.catalog[s.companies[i].type] else { return }
        var list = stored(s.companies[i], bd)
        body(&list)
        store(&s, i, list)
    }

    static func refusal(_ s: GameState, companyID: Int, itemID: String?, data: GameData) -> String? {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return "That company no longer exists." }
        guard co.status == .open else { return "Only an open company sets item prices." }
        if let id = itemID, hiddenIDs(co).contains(id) { return "That item no longer exists." }
        if let id = itemID, !items(co, bd).contains(where: { $0.id == id }) { return "That item no longer exists." }
        return nil
    }

    static func setPrice(_ s: inout GameState, companyID: Int, itemID: String, price: Double, data: GameData) {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return }
        let market = marketTicket(co, bd, World(state: s, data: data)) * (items(co, bd).first { $0.id == itemID }?.ratio ?? 1)
        mutate(&s, companyID: companyID, data: data) { list in
            if let k = list.firstIndex(where: { $0.id == itemID }), market > 0 { list[k].priceMultiplier = clamp(price / market, range(for: bd).lowerBound, range(for: bd).upperBound) }
        }
    }

    static func setDiscount(_ s: inout GameState, companyID: Int, itemID: String, percent: Double, weeks: Int, data: GameData) {
        mutate(&s, companyID: companyID, data: data) { list in
            guard let k = list.firstIndex(where: { $0.id == itemID }) else { return }
            list[k].discountPercent = percent > 0 ? percent : 0
            list[k].discountWeeks = percent > 0 ? weeks : 0
        }
    }


    static func remove(_ s: inout GameState, companyID: Int, itemID: String) {
        guard let i = s.companyIndex(companyID) else { return }
        var pick: [String: JSONValue] = s.companies[i].value(pickKey).object
        var hide: [JSONValue] = pick["hide"]?.array ?? []
        if !hide.contains(where: { $0.string == itemID }) { hide.append(.string(itemID)) }
        pick["hide"] = .array(hide)
        s.companies[i].set(pickKey, .object(pick))
    }

    static func add(_ s: inout GameState, companyID: Int, name: String, isService svc: Bool, data: GameData) {
        if let i = s.companyIndex(companyID), let bd = data.catalog[s.companies[i].type] {
            let co = s.companies[i]
            MarketPressure.addLift(&s, i, lift: MarketPressure.addedLift(co, category: svc != isService(bd)))
        }
        let hidden: Set<String> = s.company(companyID).map(hiddenIDs) ?? []
        mutate(&s, companyID: companyID, data: data) { list in
            let onSale = list.filter { !hidden.contains($0.id) }
            let v = onSale.reduce(0.0) { $0 + $1.unitShare }
            let qn = onSale.isEmpty || v <= 0 ? 1 : v / (Double(onSale.count) + v)
            for k in list.indices { list[k].unitShare *= 1 - qn }
            var n = 1
            while list.contains(where: { $0.id == "n\(n)" }) { n += 1 }
            list.append(Item(id: "n\(n)", name: name, isService: svc, unitShare: qn, ratio: 1, priceMultiplier: 1, discountPercent: 0, discountWeeks: 0))
        }
    }
}
