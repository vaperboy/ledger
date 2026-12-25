import Foundation
import GameCore
import Countries
import Finance

public enum GoodsFlow {
    static let weeklyValueKey = "gv"
    static let peakValueKey = "gvp"
    static let peakMemory = 0.9
    static let filledKey = "gf"
    public static let orderedKey = "gin"
    public static let coveredKey = "gcv"
    public static let expressLabel = "Express delivery"
    public static func expressBook(_ category: String) -> String { "x" + category }

    public static let serviceMarkup = 1.5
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

    public static func tradePrice(_ good: GoodID, _ co: Company, _ w: World) -> Double {
        GoodsMarket.landedPrice(good, GoodsUse.unitPrice(good, co, w))
    }

    public static func weeklyUnits(_ co: Company, _ bd: Trade, _ w: World, headroom: Bool = true) -> [(good: GoodID, quantity: Double)] {
        var out: [GoodID: Double] = [:]
        if let plan = plan(co), plan.share > 0 {
            for need in stockNeeds(valueAtReference: weeklyNeed(co, bd, w) / (headroom ? 1 : restockHeadroom), plan: plan, co, w) { out[need.good, default: 0] += need.quantity }
        }
        for input in FarmFactory.weeklyInputs(w.state, co) { out[input.good, default: 0] += input.quantity }
        let base = CompanyCosts.fixedOverhead(co, bd, w)
        for line in OverheadShape.lines(bd.id) {
            let unit = tradePrice(line.good, co, w)
            guard unit > 0 else { continue }
            out[line.good, default: 0] += base * line.share * (line.good == OverheadShape.powerGood ? PremisesLooks.powerFactor(w.state, businessID: co.id) : 1) / unit
        }
        return out.map { (good: $0.key, quantity: $0.value) }.sorted { $0.good.rawValue < $1.good.rawValue }
    }

    public static func weeklyValue(_ co: Company) -> Double { co.num(weeklyValueKey) }

    public static func lastFill(_ co: Company) -> Double { co.value(filledKey).isNull ? 1 : co.num(filledKey) }

    public static func needs(valueAtReference value: Double, plan: GoodsUse.Plan, _ co: Company, _ w: World) -> [(good: GoodID, quantity: Double)] {
        plan.weights.compactMap { weight in
            let unit = tradePrice(weight.good, co, w)
            guard unit > 0 else { return nil }
            return (weight.good, value * weight.weight / unit)
        }
    }

    public static func stockNeeds(valueAtReference value: Double, plan: GoodsUse.Plan, _ co: Company, _ w: World) -> [(good: GoodID, quantity: Double)] {
        needs(valueAtReference: value, plan: plan, co, w).map { (good: $0.good, quantity: $0.quantity * (1 - LocalGoods.share(co, $0.good))) }
    }

    public static func stockOnHand(_ s: GameState, _ co: Company, good: GoodID) -> Double {
        s.marketStockQuantity(of: s.playerOwner, good: good, countryCode: co.countryCode, forBusiness: co.id)
    }

    public static func fill(_ s: GameState, _ co: Company, valueNeeded value: Double, countingOrders: Bool = false, _ w: World) -> Double {
        guard value > 0, let plan = plan(co) else { return 1 }
        var covered = 0.0
        for need in needs(valueAtReference: value, plan: plan, co, w) {
            let unit = tradePrice(need.good, co, w)
            let ordered = countingOrders ? co.value(orderedKey)[need.good.rawValue].double : 0
            let local = need.quantity * LocalGoods.share(co, need.good)
            covered += (local + min(stockOnHand(s, co, good: need.good) + ordered, need.quantity - local)) * unit
        }
        return clamp(covered / value, 0, 1)
    }

    public static func weeklyNeed(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let known = max(weeklyValue(co), co.num(peakValueKey))
        return (known > 0 ? known : openingValue(co, bd, w) / openingWeeks) * restockHeadroom
    }

    public static func availability(_ s: GameState, _ co: Company, _ bd: Trade, _ w: World) -> Double {
        guard let plan = plan(co), plan.share > 0, s.cash > committedCash(s, countries: w.countries, trades: w.catalog) else { return 1 }
        let known = weeklyValue(co)
        let value = known > 0 ? known : openingValue(co, bd, w) / openingWeeks
        return 1 - plan.share * (1 - fill(s, co, valueNeeded: value, countingOrders: true, w))
    }

    static func shortfallPrice(_ s: GameState, _ co: Company, good: GoodID, unit: Double) -> Double {
        if GoodsMarket.priceClass(of: good) != nil { return GoodsMarket.importPrice(s, good, countryCode: co.countryCode, listPrice: unit) * DeliveryRules.importFactor(s, countryCode: co.countryCode) }
        return unit * (good == OverheadShape.powerGood ? 1 : serviceMarkup)
    }

    public static func isCovered(_ co: Company, good: GoodID) -> Bool { co.value(coveredKey).array.contains { $0.string == good.rawValue } }

    private static func expressSurcharge(_ co: Company, good: GoodID, price: Double) -> Double {
        GoodsMarket.priceClass(of: good) == nil || isCovered(co, good: good) ? 0 : price * (GoodsMarket.rules.expressMarkup - 1)
    }

    private static func buyShortfall(_ s: inout GameState, _ co: Company, good: GoodID, unit: Double, units: Double, expressCategory: String?) -> Double {
        guard units > 0 else { return 0 }
        let price = shortfallPrice(s, co, good: good, unit: unit)
        if ServiceHelp.isService(good) { GoodsMarket.bought(&s, good, co.countryCode, units: units) } else { GoodsMarket.imported(&s, good, co.countryCode, units: units) }
        if let expressCategory {
            let surcharge = jsRound(units * expressSurcharge(co, good: good, price: price))
            if surcharge > 0 {
                Payments.companyPays(&s, companyID: co.id, amount: surcharge, category: expressCategory, label: expressLabel)
                Payments.book(&s, companyID: co.id, category: expressBook(expressCategory), amount: surcharge)
            }
        }
        return units * price
    }

    private static func buyLocal(_ s: inout GameState, _ co: Company, good: GoodID, unit: Double, units: Double) -> Double {
        guard units > 0 else { return 0 }
        GoodsMarket.bought(&s, good, co.countryCode, units: units)
        return units * GoodsMarket.localPrice(s, good, countryCode: co.countryCode, listPrice: unit)
    }

    public struct Used: Equatable, Sendable {
        public var stock = 0.0
        public var open = 0.0
        public var paid = 0.0
        public var total: Double { stock + open + paid }
    }

    public static func supplyFactor(_ s: GameState, _ co: Company, good: GoodID, _ w: World) -> Double {
        let unit = GoodsUse.unitPrice(good, co, w)
        guard unit > 0 else { return 1 }
        let lots = s.marketLots(of: s.playerOwner, good: good, countryCode: co.countryCode, forBusiness: co.id).sorted {
            ($0.detail[MarketStockDetail.week]?.int ?? 0, $0.ref.id) < ($1.detail[MarketStockDetail.week]?.int ?? 0, $1.ref.id)
        }
        let ceiling = shortfallPrice(s, co, good: good, unit: unit) / unit
        guard let first = lots.first, (first.detail[MarketStockDetail.quantity]?.double ?? 0) >= 1 else { return ceiling }
        return min(ceiling, max(0.5, (first.detail[MarketStockDetail.unitCost]?.double ?? unit) / unit))
    }

    public static func consumeLine(_ s: inout GameState, companyIndex i: Int, good: GoodID, valueAtReference value: Double, priceFactor: Double = 1, express: Bool = true, _ w: World) -> Used {
        let co = s.companies[i]
        let unit = GoodsUse.unitPrice(good, co, w)
        guard value > 0, unit > 0 else { return Used() }
        let quantity = value / tradePrice(good, co, w)
        let got = s.takeMarketGoods(owner: s.playerOwner, good: good, quantity: quantity, countryCode: co.countryCode, forBusiness: co.id)
        var missing = max(0, quantity - got.quantity)
        if ServiceHelp.isService(good) {
            let help = ServiceHelp.use(&s, companyID: co.id, good: good, units: missing, w)
            missing -= help.units
            let spot = buyShortfall(&s, co, good: good, unit: unit, units: missing, expressCategory: nil)
            return Used(stock: got.cost, open: (spot + help.billed) * priceFactor, paid: help.paid)
        }
        return Used(stock: got.cost, open: buyShortfall(&s, co, good: good, unit: unit, units: missing, expressCategory: express ? "oth" : nil) * priceFactor)
    }

    public static func consume(_ s: inout GameState, companyIndex i: Int, valueNeeded value: Double, availability: Double, _ w: World) -> Used {
        let co = s.companies[i]
        guard let plan = plan(co) else { return Used() }
        var used = Used()
        var needed = 0.0
        var taken = 0.0
        for need in needs(valueAtReference: value, plan: plan, co, w) {
            let unit = GoodsUse.unitPrice(need.good, co, w)
            let local = need.quantity * LocalGoods.share(co, need.good)
            let stocked = need.quantity - local
            let got = s.takeMarketGoods(owner: s.playerOwner, good: need.good, quantity: stocked, countryCode: co.countryCode, forBusiness: co.id)
            used.stock += got.cost
            used.open += buyShortfall(&s, co, good: need.good, unit: unit, units: stocked - got.quantity, expressCategory: "cogs")
            used.open += buyLocal(&s, co, good: need.good, unit: unit, units: local)
            needed += stocked * tradePrice(need.good, co, w)
            taken += got.quantity * tradePrice(need.good, co, w)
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
        committedCash(s, countries: data.countries, trades: data.catalog, weeks: weeks)
    }

    static func committedCash(_ s: GameState, countries: CountryBook, trades: TradeCatalog, weeks: Double = reserveWeeks) -> Double {
        let weeklyRent = s.companies.filter { $0.status.isLive }.reduce(0) { $0 + s.totalWeeklyRent(of: $1) }
        let loanPayments = s.loans.reduce(0) { $0 + $1.monthlyPayment }
        return s.bills.totalOwed + TaxBills.billDue(s) + (FinanceContext(countries: countries, trades: trades).weeklyPayroll(s) + weeklyRent) * weeks + loanPayments
    }

    public static func restockBudget(_ s: GameState, _ co: Company, data: GameData) -> Double {
        max(0, s.cash - committedCash(s, data: data))
    }

    public static func openingBudget(_ s: GameState, data: GameData) -> Double {
        let committed = committedCash(s, data: data)
        return max(0, s.cash - committed, min(s.cash, committed) * lowCashShare)
    }
}
