import Foundation
import GameCore
import Finance

public enum GoodsFlow {
    static let weeklyValueKey = "gv"
    static let peakValueKey = "gvp"
    static let peakMemory = 0.9
    static let filledKey = "gf"

    public static let openMarketMarkup = 1.5
    public static let restockHeadroom = 1.7
    public static let reserveWeeks = 1.0
    public static let lowCashShare = 0.25

    public static func plan(_ co: Company) -> GoodsUse.Plan? {
        if let plan = GoodsUse.plan(co.type) { return plan }
        return OverheadShape.lines(co.type).isEmpty ? nil : GoodsUse.Plan(share: 0, weights: [])
    }

    public static func lineGoods(_ co: Company) -> [GoodID] { OverheadShape.lines(co.type).map(\.good) }

    public static func uses(_ co: Company, good: GoodID) -> Bool {
        plan(co)?.weights.contains { $0.good == good } == true || lineGoods(co).contains(good)
    }

    public static func weeklyUnits(_ co: Company, _ bd: Trade, _ w: World) -> [(good: GoodID, quantity: Double)] {
        var out: [GoodID: Double] = [:]
        if let plan = plan(co), plan.share > 0 {
            for need in needs(valueAtReference: weeklyNeed(co, bd, w), plan: plan, co, w) { out[need.good, default: 0] += need.quantity }
        }
        let base = CompanyCosts.fixedOverhead(co, bd, w)
        for line in OverheadShape.lines(bd.id) {
            let unit = GoodsUse.unitPrice(line.good, co, w)
            guard unit > 0 else { continue }
            out[line.good, default: 0] += base * line.share / unit
        }
        return out.map { (good: $0.key, quantity: $0.value) }.sorted { $0.good.rawValue < $1.good.rawValue }
    }

    public static func weeklyValue(_ co: Company) -> Double { co.num(weeklyValueKey) }

    public static func lastFill(_ co: Company) -> Double { co.value(filledKey).isNull ? 1 : co.num(filledKey) }

    public static func needs(valueAtReference value: Double, plan: GoodsUse.Plan, _ co: Company, _ w: World) -> [(good: GoodID, quantity: Double)] {
        plan.weights.compactMap { weight in
            let unit = GoodsUse.unitPrice(weight.good, co, w)
            guard unit > 0 else { return nil }
            return (weight.good, value * weight.weight / unit)
        }
    }

    public static func stockOnHand(_ s: GameState, _ co: Company, good: GoodID) -> Double {
        s.marketStockQuantity(of: s.playerOwner, good: good, countryCode: co.countryCode, forBusiness: co.id)
    }

    public static func fill(_ s: GameState, _ co: Company, valueNeeded value: Double, _ w: World) -> Double {
        guard value > 0, let plan = plan(co) else { return 1 }
        var covered = 0.0
        for need in needs(valueAtReference: value, plan: plan, co, w) {
            let unit = GoodsUse.unitPrice(need.good, co, w)
            covered += min(stockOnHand(s, co, good: need.good), need.quantity) * unit
        }
        return clamp(covered / value, 0, 1)
    }

    public static func weeklyNeed(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let known = max(weeklyValue(co), co.num(peakValueKey))
        return (known > 0 ? known : openingValue(co, bd, w) / openingWeeks) * restockHeadroom
    }

    public static func availability(_ s: GameState, _ co: Company, _ bd: Trade, _ w: World) -> Double { 1 }

    public struct Used: Equatable, Sendable {
        public var stock = 0.0
        public var open = 0.0
        public var total: Double { stock + open }
    }

    public static func supplyFactor(_ s: GameState, _ co: Company, good: GoodID, _ w: World) -> Double {
        let unit = GoodsUse.unitPrice(good, co, w)
        guard unit > 0 else { return 1 }
        let lots = s.marketLots(of: s.playerOwner, good: good, countryCode: co.countryCode, forBusiness: co.id).sorted {
            ($0.detail[MarketStockDetail.week]?.int ?? 0, $0.ref.id) < ($1.detail[MarketStockDetail.week]?.int ?? 0, $1.ref.id)
        }
        guard let first = lots.first, (first.detail[MarketStockDetail.quantity]?.double ?? 0) >= 1 else { return openMarketMarkup }
        return min(openMarketMarkup, max(0.5, (first.detail[MarketStockDetail.unitCost]?.double ?? unit) / unit))
    }

    public static func consumeLine(_ s: inout GameState, companyIndex i: Int, good: GoodID, valueAtReference value: Double, priceFactor: Double = 1, _ w: World) -> Used {
        let co = s.companies[i]
        let unit = GoodsUse.unitPrice(good, co, w)
        guard value > 0, unit > 0 else { return Used() }
        let quantity = value / unit
        let got = s.takeMarketGoods(owner: s.playerOwner, good: good, quantity: quantity, countryCode: co.countryCode, forBusiness: co.id)
        let missing = max(0, quantity - got.quantity)
        GoodsMarket.wanted(&s, good, co.countryCode, units: missing)
        let markup = good == OverheadShape.powerGood ? 1 : openMarketMarkup
        return Used(stock: got.cost, open: missing * unit * priceFactor * markup)
    }

    public static func consume(_ s: inout GameState, companyIndex i: Int, valueNeeded value: Double, availability: Double, _ w: World) -> Used {
        let co = s.companies[i]
        guard let plan = plan(co) else { return Used() }
        var used = Used()
        var needed = 0.0
        var taken = 0.0
        for need in needs(valueAtReference: value, plan: plan, co, w) {
            let unit = GoodsUse.unitPrice(need.good, co, w)
            let got = s.takeMarketGoods(owner: s.playerOwner, good: need.good, quantity: need.quantity, countryCode: co.countryCode, forBusiness: co.id)
            used.stock += got.cost
            used.open += max(0, need.quantity - got.quantity) * unit * openMarketMarkup
            GoodsMarket.wanted(&s, need.good, co.countryCode, units: need.quantity - got.quantity)
            needed += need.quantity * unit
            taken += got.quantity * unit
        }
        if value > 0 {
            let wanted = value / max(0.25, availability)
            s.companies[i].set(weeklyValueKey, .number(wanted))
            s.companies[i].set(peakValueKey, .number(max(wanted, s.companies[i].num(peakValueKey) * peakMemory)))
        }
        s.companies[i].set(filledKey, .number(needed > 0 ? taken / needed : 1))
        return used
    }

    public static func openingValue(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        guard let plan = plan(co), bd.id != CarDealer.tradeID else { return 0 }
        let city = w.city(co)
        let dem = city?.demand ?? 1, price = city?.price ?? 1
        let weekly = (bd.normalDemand == 0 ? 1 : bd.normalDemand) * bd.ticket * max(0.05, bd.costOfSales == 0 ? 0.3 : bd.costOfSales) * min(1, dem + 0.1) * price
        return weekly * max(0.5, co.size) * plan.share * openingWeeks
    }

    public static let openingWeeks = 1.5

    public static func coverWeeks(_ co: Company) -> Double { [1.15, 1.4, 1.8][StockHandling.level(co)] }

    public static func committedCash(_ s: GameState, data: GameData, weeks: Double = reserveWeeks) -> Double {
        let weeklyRent = s.companies.filter { $0.status.isLive }.reduce(0) { $0 + s.totalWeeklyRent(of: $1) }
        let loanPayments = s.loans.reduce(0) { $0 + $1.monthlyPayment }
        return s.bills.totalOwed + (FinanceContext(countries: data.countries, trades: data.catalog).weeklyPayroll(s) + weeklyRent) * weeks + loanPayments
    }

    public static func restockBudget(_ s: GameState, _ co: Company, data: GameData) -> Double {
        max(0, s.cash - committedCash(s, data: data))
    }

    public static func openingBudget(_ s: GameState, data: GameData) -> Double {
        let committed = committedCash(s, data: data)
        return max(0, s.cash - committed, min(s.cash, committed) * lowCashShare)
    }
}
