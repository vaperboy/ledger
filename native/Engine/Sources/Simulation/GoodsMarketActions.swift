import Foundation
import GameCore
import Businesses
import PlayerMarket
import Production

public struct ImportQuote: Equatable, Sendable {
    public var good: GoodID
    public var countryCode: String
    public var quantity: Int
    public var unitPrice: Double
    public var total: Double
    public var days: Int
}

public struct AveragePriceRead: Equatable, Sendable {
    public var price: Double
    public var estimated: Bool
    public var asking: Double?

    public init(price: Double, estimated: Bool, asking: Double? = nil) {
        self.price = price
        self.estimated = estimated
        self.asking = asking
    }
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
        guard quantity > 0, GoodsMarket.priceClass(of: good) != nil, let list = MarketCatalog(state: state, data: data).listPrice(good, countryCode: code),
              GoodsMarket.mayOfferImport(state, good, countryCode: code) else { return nil }
        let unit = CentRounding.cents(GoodsMarket.importUnit(state, good, countryCode: code, listPrice: list, factor: 1))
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

    public var itemPriceKeys: [String] {
        let luxury = Luxury.categories.flatMap(\.items).map { ItemMarket.luxuryKey($0.id) }
        let trades = Set(state.companies.map(\.type)).sorted().compactMap { data.catalog[$0] }
        let equipment = trades.flatMap { trade in trade.allEquipment.filter { $0.vehicleModels == nil && $0.id != "fit" }.map { ModelKey.equipment(trade: trade.id, equipmentID: $0.id) } }
        let vehicles = data.catalog.tables.vehicles.keys.sorted().map { ModelKey.vehicle(modelID: $0) }
        let machines = ProductionCatalogue.machineModels
        return luxury + (vehicles + machines + equipment).map(ItemMarket.modelKey) + ArtifactCatalog.defs.map { ItemMarket.artifactKey($0.id) }
    }

    public func averagePrice(good: GoodID, countryCode: String? = nil) -> AveragePriceRead? {
        let code = countryCode ?? state.homeCountryCode
        return goodsRow(good, countryCode: code).map { AveragePriceRead(price: $0.price, estimated: !GoodsMarket.isQuoted(state, good, countryCode: code)) }
    }

    public func averagePrice(model: String, countryCode: String? = nil) -> AveragePriceRead? {
        let code = countryCode ?? state.homeCountryCode
        guard let catalogue = MarketCatalog(state: state, data: data).modelBase(model, countryCode: code) else { return nil }
        return average(ItemMarket.modelKey(model), countryCode: code, catalogue: UsedPrice.fromBase(catalogue, ageYears: 0))
    }

    public func averagePrice(asset ref: AssetRef) -> AveragePriceRead? {
        guard let model = state.holdings.record(ref)?.detail[MarketHoldingDetail.model]?.string else { return nil }
        return averagePrice(model: model)
    }

    public func averagePrice(luxury itemID: String) -> AveragePriceRead? {
        Luxury.item(itemID).flatMap { average(ItemMarket.luxuryKey(itemID), countryCode: state.homeCountryCode, catalogue: $0.price) }
    }

    public func averagePrice(artifact defID: String) -> AveragePriceRead? {
        marketQuote(ItemMarket.artifactKey(defID)).map { AveragePriceRead(price: $0.buy, estimated: $0.estimated) }
    }

    private func average(_ key: String, countryCode: String, catalogue: Double) -> AveragePriceRead {
        guard let quote = marketQuote(key, countryCode: countryCode) else { return AveragePriceRead(price: CentRounding.cents(catalogue), estimated: true) }
        return AveragePriceRead(price: CentRounding.cents(catalogue * quote.buy / quote.base), estimated: quote.estimated)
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

    public mutating func applySharedGoodsPrices(_ quotes: [GoodsMarketQuote], quotedAt: Double) {
        guard !quotes.isEmpty else { return }
        update { s, _, _ in
            GoodsMarket.apply(&s, quotes: quotes)
            GoodsMarket.setRequiresSharedPrices(&s, true)
            GoodsMarket.setQuotedAt(&s, quotedAt)
        }
        update { s, data, _ in
            var world = s.marketWorld
            let catalog = MarketCatalog(state: s, data: data)
            for code in Set(quotes.map(\.countryCode)).sorted() { s.refreshImportOffers(world: &world, catalog: catalog, onlyCountry: code) }
            s.marketWorld = world
        }
    }

    public var sharedGoodsPricesAt: Double? { GoodsMarket.quotedAt(state) }
}
