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

extension MarketWorld: IncrementallyStored {
    func incrementalJSON(previous: Any, previousJSON: JSONValue) -> JSONValue? {
        guard let old = previous as? MarketWorld, case .object(var object) = previousJSON else { return nil }
        if market != old.market {
            guard let listings = Self.listingsJSON(market.listings, old: old.market.listings, oldJSON: previousJSON["market"]["listings"].array) else { return nil }
            var shell = market
            shell.listings = []
            var marketJSON = JSONValue(encoding: shell)
            marketJSON["listings"] = .array(listings)
            object["market"] = marketJSON
        }
        if computerCash != old.computerCash { object["computerCash"] = JSONValue(encoding: computerCash) }
        if deliveries != old.deliveries { object["deliveries"] = JSONValue(encoding: deliveries) }
        if itemSales != old.itemSales { object["itemSales"] = JSONValue(encoding: itemSales) }
        if notices != old.notices { object["notices"] = JSONValue(encoding: notices) }
        if feesPaid != old.feesPaid { object["feesPaid"] = JSONValue(encoding: feesPaid) }
        if shippingPaid != old.shippingPaid { object["shippingPaid"] = JSONValue(encoding: shippingPaid) }
        if productionSpent != old.productionSpent { object["productionSpent"] = JSONValue(encoding: productionSpent) }
        if businessListings != old.businessListings { object["businessListings"] = JSONValue(encoding: businessListings) }
        if seeded != old.seeded { object["seeded"] = JSONValue(encoding: seeded) }
        return .object(object)
    }

    private static func listingsJSON(_ listings: [Listing], old: [Listing], oldJSON: [JSONValue]) -> [JSONValue]? {
        guard old.count == oldJSON.count else { return nil }
        var index: [Int: Int] = [:]
        index.reserveCapacity(old.count)
        for (position, listing) in old.enumerated() { index[listing.id] = position }
        var out: [JSONValue] = []
        out.reserveCapacity(listings.count)
        for listing in listings {
            if let position = index[listing.id], old[position] == listing { out.append(oldJSON[position]) } else { out.append(JSONValue(encoding: listing)) }
        }
        return out
    }
}

public extension GameState {
    func marketAsset(listingID: Int) -> AssetRef? { marketWorld.market.listing(listingID)?.assets.first }
}

extension GameState {
    var marketWorld: MarketWorld {
        get { storedWorld(StateKey.playerMarket, MarketWorld.self) ?? MarketWorld() }
        set {
            storeWorld(StateKey.playerMarket, newValue)
            if let next = newValue.deliveries.map(\.arrivesOnDay).min() {
                rest[StateKey.playerMarketNextDelivery] = .number(Double(next))
            } else {
                rest[StateKey.playerMarketNextDelivery] = nil
            }
        }
    }

    var marketToday: Int { week * 7 + day }
}
