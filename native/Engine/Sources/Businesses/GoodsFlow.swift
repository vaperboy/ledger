import Foundation
import GameCore
import Finance

public enum GoodsFlow {
    static let weeklyValueKey = "gv"
    static let peakValueKey = "gvp"
    static let peakMemory = 0.9
    static let filledKey = "gf"

    public static func plan(_ co: Company) -> GoodsUse.Plan? { GoodsUse.plan(co.type) }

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
        return known > 0 ? known : openingValue(co, bd, w) / openingWeeks
    }

    public static func availability(_ s: GameState, _ co: Company, _ bd: Trade, _ w: World) -> Double {
        guard plan(co) != nil else { return 1 }
        return clamp(fill(s, co, valueNeeded: weeklyNeed(co, bd, w), w), 0, 1)
    }

    public static func consume(_ s: inout GameState, companyIndex i: Int, valueNeeded value: Double, availability: Double, _ w: World) -> Double {
        let co = s.companies[i]
        guard let plan = plan(co) else { return 0 }
        var cost = 0.0
        var needed = 0.0
        var taken = 0.0
        for need in needs(valueAtReference: value, plan: plan, co, w) {
            let unit = GoodsUse.unitPrice(need.good, co, w)
            let got = s.takeMarketGoods(owner: s.playerOwner, good: need.good, quantity: need.quantity, countryCode: co.countryCode, forBusiness: co.id)
            cost += got.cost
            needed += need.quantity * unit
            taken += got.quantity * unit
        }
        if value > 0 {
            let wanted = value / max(0.25, availability)
            s.companies[i].set(weeklyValueKey, .number(wanted))
            s.companies[i].set(peakValueKey, .number(max(wanted, s.companies[i].num(peakValueKey) * peakMemory)))
        }
        s.companies[i].set(filledKey, .number(needed > 0 ? taken / needed : 1))
        return cost
    }

    public static func openingValue(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        guard let plan = plan(co) else { return 0 }
        let city = w.city(co)
        let dem = city?.demand ?? 1, price = city?.price ?? 1
        let weekly = (bd.normalDemand == 0 ? 1 : bd.normalDemand) * bd.ticket * max(0.05, bd.costOfSales == 0 ? 0.3 : bd.costOfSales) * min(1, dem + 0.1) * price
        return weekly * max(0.5, co.size) * plan.share * openingWeeks
    }

    public static let openingWeeks = 1.5

    public static func coverWeeks(_ co: Company) -> Double { [1.15, 1.4, 1.8][StockHandling.level(co)] }

    public static func restockBudget(_ s: GameState, _ co: Company, data: GameData) -> Double {
        let room = s.cash - ManagerModel.weekCost(s, co, data: data) * 3
        guard co.managerID != nil else { return max(0, room) }
        return max(0, min(room, ManagerModel.spendLimit(of: co, s, data: data)))
    }
}
