import Foundation
import GameCore

public struct ItemSource: Equatable, Sendable {
    public var goods: [GoodID]
    public var goodsNames: [String]
    public var isLocal: Bool
    public var localGoodsCost: Double
    public var usualGoodsCost: Double
    public var localUnitCost: Double
    public var usualUnitCost: Double
    public var localDays: Int
    public var usualDays: Int
    public var usualIsImport = true
    public var localQuality: Double
    public var unitCost: Double { isLocal ? localUnitCost : usualUnitCost }
    public func unitCost(local: Bool) -> Double { local ? localUnitCost : usualUnitCost }
}

public enum LocalGoods {
    static var rules: GoodsMarketRules.Local { GoodsMarket.rules.local }

    static func canBeLocal(_ good: GoodID) -> Bool { !rules.never.contains(good.rawValue) && GoodsMarket.priceClass(of: good) != nil }

    static func plan(_ co: Company, _ bd: Trade) -> GoodsUse.Plan? {
        guard CompanyWeek.sellsByDemand(bd), let plan = GoodsUse.plan(co.type), plan.share > 0, plan.weights.contains(where: { canBeLocal($0.good) }) else { return nil }
        return plan
    }

    static func share(_ co: Company) -> Double {
        let raw = co.value(SalesItems.key).array
        guard raw.contains(where: { $0["loc"].bool }) else { return 0 }
        let hidden = SalesItems.hiddenIDs(co)
        let onSale = raw.map(SalesItems.decode).filter { !hidden.contains($0.id) }
        let total = onSale.reduce(0.0) { $0 + $1.revenueWeight }
        return total > 0 ? onSale.reduce(0.0) { $0 + ($1.isLocal ? $1.revenueWeight : 0) } / total : 0
    }

    static func share(_ co: Company, _ good: GoodID) -> Double { canBeLocal(good) ? share(co) : 0 }

    private static func localWeight(_ plan: GoodsUse.Plan) -> Double { plan.share * plan.weights.filter { canBeLocal($0.good) }.reduce(0) { $0 + $1.weight } }

    private static var surcharge: Double { rules.markup / GoodsMarket.rules.importMarkupHigh - 1 }

    static func costFactor(_ co: Company, _ bd: Trade) -> Double {
        let share = share(co)
        guard share > 0, let plan = plan(co, bd) else { return 1 }
        return 1 + localWeight(plan) * share * surcharge
    }

    static func itemCostFactor(_ co: Company, _ bd: Trade, _ item: SalesItems.Item) -> Double {
        guard item.isLocal, let plan = plan(co, bd) else { return 1 }
        return 1 + localWeight(plan) * surcharge
    }

    static func quality(_ co: Company, _ bd: Trade) -> Double {
        let share = share(co)
        guard share > 0, let plan = plan(co, bd) else { return 0 }
        return rules.quality * localWeight(plan) * share
    }

    public static func source(_ s: GameState, companyID: Int, itemID: String, data: GameData) -> ItemSource? {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], let plan = plan(co, bd),
              let item = SalesItems.items(co, bd).first(where: { $0.id == itemID }),
              let live = ItemModels.liveProfit(s, companyID: companyID, itemID: itemID, price: 0, data: data) else { return nil }
        let goods = plan.weights.filter { canBeLocal($0.good) }.sorted { ($1.weight, $0.good.rawValue) < ($0.weight, $1.good.rawValue) }.map(\.good)
        let usual = live.cost / itemCostFactor(co, bd, item)
        var local = item
        local.isLocal = true
        let weight = localWeight(plan)
        return ItemSource(goods: goods, goodsNames: goods.compactMap { GoodsMarket.good($0)?.name }, isLocal: item.isLocal,
                          localGoodsCost: usual * weight * (1 + surcharge), usualGoodsCost: usual * weight,
                          localUnitCost: usual * itemCostFactor(co, bd, local), usualUnitCost: usual,
                          localDays: rules.deliveryDays, usualDays: GoodsMarket.rules.deliveryDays,
                          localQuality: rules.quality * weight * (item.revenueWeight / max(1e-9, SalesItems.items(co, bd).reduce(0) { $0 + $1.revenueWeight })))
    }

    public static func setLocal(_ s: inout GameState, companyID: Int, itemID: String, _ on: Bool, data: GameData) {
        SalesItems.mutate(&s, companyID: companyID, data: data) { list in
            if let k = list.firstIndex(where: { $0.id == itemID }) { list[k].isLocal = on }
        }
    }
}
