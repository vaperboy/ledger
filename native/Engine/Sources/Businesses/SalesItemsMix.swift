import Foundation
import GameCore

extension SalesItems {
    struct ModelledSale {
        var itemID: String
        var units: Double
        var marketPrice: Double
        var revenue: Double
    }

    static func modelledMix(_ co: Company, _ bd: Trade, _ w: World) -> [ModelledSale] {
        let shape = shape(co, bd, w), ticket = marketTicket(co, bd, w)
        return items(co, bd).map { item in
            let units = item.unitShare * demandMultiplier(priceRatio: item.effectiveMultiplier, shape: shape)
            let market = ticket * item.ratio
            return ModelledSale(itemID: item.id, units: units, marketPrice: market, revenue: units * market * item.effectiveMultiplier)
        }
    }
}
