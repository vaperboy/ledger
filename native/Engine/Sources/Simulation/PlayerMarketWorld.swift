import Foundation
import GameCore
import PlayerMarket

struct MarketWorld: Codable, Equatable, Sendable {
    static let itemSalesKept = 200
    static let noticesKept = 100

    var market = MarketState()
    var computerCash: [String: Double] = [:]
    var deliveries: [Delivery] = []
    var itemSales: [TradeRecord] = []
    var notices: [MarketNotice] = []
    var feesPaid = 0.0
    var shippingPaid = 0.0
    var productionSpent = 0.0
    var businessListings: [Int: Int] = [:]
    var seeded = false

    mutating func addNotices(_ list: [MarketNotice]) {
        notices.append(contentsOf: list)
        if notices.count > Self.noticesKept { notices.removeFirst(notices.count - Self.noticesKept) }
    }

    mutating func addItemSale(_ trade: TradeRecord) {
        itemSales.append(trade)
        if itemSales.count > Self.itemSalesKept { itemSales.removeFirst(itemSales.count - Self.itemSalesKept) }
    }
}

extension GameState {
    var marketWorld: MarketWorld {
        get { rest[StateKey.playerMarket]?.decoded(as: MarketWorld.self) ?? MarketWorld() }
        set {
            rest[StateKey.playerMarket] = JSONValue(encoding: newValue)
            if let next = newValue.deliveries.map(\.arrivesOnDay).min() {
                rest[StateKey.playerMarketNextDelivery] = .number(Double(next))
            } else {
                rest[StateKey.playerMarketNextDelivery] = nil
            }
        }
    }

    var marketToday: Int { week * 7 + day }
}
