import GameCore
import PlayerMarket
import Simulation

struct TradeBrowseSummary: ScreenSummary {
    var rows: [MarketListingRow] = []
    var countryName = ""

    static func make(_ e: GameEngine, kind: ListingKind, countryCode: String) -> TradeBrowseSummary {
        TradeBrowseSummary(rows: MarketplaceBridge.isListedInMarketplace(kind) ? e.marketListings(kind: kind, countryCode: countryCode).filter { !$0.isMine } : [], countryName: e.marketCountryName(countryCode))
    }
}

struct TradeBuySummary: ScreenSummary {
    var row: MarketListingRow?
    var quote: MarketBuyQuote?
    var moves: MarketBusinessMoves?
    var cash = 0.0

    static func make(_ e: GameEngine, listingID: Int, quantity: Int) -> TradeBuySummary {
        TradeBuySummary(row: e.marketListingRow(listingID), quote: e.marketBuyQuote(listingID: listingID, quantity: quantity), moves: e.marketBusinessMoves(listingID: listingID), cash: e.state.cash)
    }
}

struct TradeMineSummary: ScreenSummary {
    var listings: [MarketListingRow] = []
    var deliveries: [MarketDeliveryRow] = []
    var leases: [MarketLeaseRow] = []

    static func make(_ e: GameEngine) -> TradeMineSummary {
        TradeMineSummary(listings: e.myMarketListings(), deliveries: e.marketDeliveries(), leases: e.marketLeases())
    }
}

struct TradeSellSummary: ScreenSummary {
    var goods: [MarketSellableGood] = []
    var machines: [MarketOwnedMachine] = []
    var properties: [MarketSellableProperty] = []
    var businesses: [MarketSellableBusiness] = []

    static func make(_ e: GameEngine) -> TradeSellSummary {
        TradeSellSummary(goods: [], machines: e.marketOwnedMachines(), properties: e.marketSellableProperties(), businesses: e.marketSellableBusinesses())
    }
}
