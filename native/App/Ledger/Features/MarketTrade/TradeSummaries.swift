import GameCore
import PlayerMarket
import Simulation

struct TradeBrowseSummary: ScreenSummary {
    var rows: [MarketListingRow] = []
    var countryName = ""

    static func make(_ e: GameEngine, kind: ListingKind, countryCode: String) -> TradeBrowseSummary {
        let kinds: [ListingKind] = kind == .wholeBusiness ? [.wholeBusiness, .businessShare] : [kind]
        let rows: [MarketListingRow] = kinds.filter { MarketplaceBridge.isListedInMarketplace($0) }.flatMap { (k: ListingKind) -> [MarketListingRow] in e.marketListings(kind: k, countryCode: countryCode).filter { !$0.isMine } }
        return TradeBrowseSummary(rows: rows, countryName: e.marketCountryName(countryCode))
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
    static func make(_ e: GameEngine) -> TradeMineSummary {
        TradeMineSummary(listings: e.myMarketListings(), deliveries: e.marketDeliveries())
    }
}

struct TradeSellSummary: ScreenSummary {
    var goods: [MarketSellableGood] = []
    var machines: [MarketOwnedMachine] = []
    var properties: [MarketSellableProperty] = []
    var places: [PlaceLettable] = []
    var businesses: [MarketSellableBusiness] = []

    static func make(_ e: GameEngine) -> TradeSellSummary {
        TradeSellSummary(goods: [], machines: e.marketOwnedMachines(), properties: e.marketSellableProperties(), places: e.placeLettables(), businesses: e.marketSellableBusinesses())
    }
}
