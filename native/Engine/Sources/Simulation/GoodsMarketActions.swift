import Foundation
import GameCore
import Businesses
import PlayerMarket

public struct ImportQuote: Equatable, Sendable {
    public var good: GoodID
    public var countryCode: String
    public var quantity: Int
    public var unitPrice: Double
    public var total: Double
    public var days: Int
}

extension GameEngine {
    public func goodsMarketQuote(_ good: GoodID, countryCode: String) -> GoodsMarketQuote? {
        let catalog = MarketCatalog(state: state, data: data)
        guard let price = catalog.goodBase(good, countryCode: countryCode) else { return nil }
        let flows = GoodsMarket.flows(state, good, countryCode: countryCode, countries: data.countries)
        return GoodsMarketQuote(good: good, countryCode: countryCode, price: price, demand: flows.demand, supply: flows.supply)
    }

    public func importQuote(_ good: GoodID, quantity: Int, countryCode: String? = nil) -> ImportQuote? {
        let code = countryCode ?? state.homeCountryCode
        guard quantity > 0, GoodsMarket.priceClass(of: good) != nil, let list = MarketCatalog(state: state, data: data).listPrice(good, countryCode: code) else { return nil }
        let unit = CentRounding.cents(GoodsMarket.importPrice(state, good, countryCode: code, listPrice: list))
        return ImportQuote(good: good, countryCode: code, quantity: quantity, unitPrice: unit, total: CentRounding.cents(unit * Double(quantity)), days: GoodsMarket.rules.deliveryDays)
    }

    @discardableResult
    public mutating func importGoods(_ good: GoodID, quantity: Int, countryCode: String? = nil) -> Result<ImportQuote, MarketError> {
        let code = countryCode ?? state.homeCountryCode
        guard let quote = importQuote(good, quantity: quantity, countryCode: code) else { return .failure(quantity > 0 ? .listingNotFound : .quantityUnavailable) }
        var result: Result<ImportQuote, MarketError> = .failure(.listingNotFound)
        update { s, data, _ in
            let catalog = MarketCatalog(state: s, data: data)
            var world = s.marketWorld
            s.refreshImportOffers(world: &world, catalog: catalog, onlyCountry: code)
            if let listing = s.importListing(of: good, countryCode: code, world: world) {
                result = s.marketBuy(listingID: listing.id, buyer: s.playerOwner, quantity: quantity, buyerCountryCode: code, world: &world, catalog: catalog).map { quote }
            }
            s.marketWorld = world
        }
        return result
    }

    public var goodsMarketCountries: [String] {
        let premises = state.buildingsOwned().map(\.plot.country) + state.companies.map(\.countryCode)
        return Set(premises + [state.homeCountryCode]).filter { !$0.isEmpty }.sorted()
    }

    public var goodsWeekReport: GoodsWeekReport? { GoodsMarket.weekReport(state, countryCode: state.homeCountryCode) }

    public func luxuryPrice(itemID: String) -> Double { Luxury.item(itemID).map { Luxury.marketPrice(state, $0) } ?? 0 }

    public func marketQuote(_ key: String, countryCode: String? = nil) -> ItemMarketQuote? {
        ItemMarket.quote(state, key, countryCode: countryCode ?? state.homeCountryCode)
    }

    public mutating func applyItemPrices(_ board: ItemMarketBoard) {
        update { s, _, _ in ItemMarket.apply(&s, board: board) }
    }

    public mutating func markGoodsReported(week: Int) {
        update { s, _, _ in GoodsMarket.markReported(&s, week: week) }
    }

    public mutating func applyGoodsMarketQuotes(_ quotes: [GoodsMarketQuote]) {
        update { s, _, _ in GoodsMarket.apply(&s, quotes: quotes) }
    }
}
