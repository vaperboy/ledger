import Foundation
import GameCore
import PlayerMarket

extension GameState {
    mutating func arriveMarketDeliveries(world: inout MarketWorld) {
        let today = marketToday
        let due = world.deliveries.filter { $0.arrivesOnDay <= today }
        guard !due.isEmpty else { return }
        world.deliveries.removeAll { $0.arrivesOnDay <= today }
        for delivery in due {
            if let good = delivery.good, delivery.assets.isEmpty {
                addMarketStock(owner: delivery.buyer, good: good, quantity: delivery.quantity, unitCost: delivery.unitCost, countryCode: delivery.toCountryCode, forBusiness: delivery.forBusiness)
            }
            for ref in delivery.assets where holdings.contains(ref) {
                setBuildingDetail(ref, MarketHoldingDetail.arrival, nil)
            }
            if delivery.buyer == playerOwner, delivery.forBusiness == nil { note("A marketplace delivery arrived.", tone: "good") }
        }
    }

    func marketGoodsInTransit(to owner: OwnerRef, world: MarketWorld, forBusiness businessID: Int? = nil) -> [GoodID: Int] {
        var incoming: [GoodID: Int] = [:]
        for delivery in world.deliveries where delivery.buyer == owner && delivery.assets.isEmpty && (businessID == nil || delivery.forBusiness == businessID) {
            if let good = delivery.good { incoming[good, default: 0] += delivery.quantity }
        }
        return incoming
    }
}
