import Foundation
import GameCore
import Businesses

extension GameEngine {
    public func goodsMarketQuote(_ good: GoodID, countryCode: String) -> GoodsMarketQuote? {
        let catalog = MarketCatalog(state: state, data: data)
        guard let price = catalog.goodBase(good, countryCode: countryCode) else { return nil }
        let flows = GoodsMarket.flows(state, good, countryCode: countryCode, countries: data.countries)
        return GoodsMarketQuote(good: good, countryCode: countryCode, price: price, demand: flows.demand, supply: flows.supply)
    }

    public mutating func applyGoodsMarketQuotes(_ quotes: [GoodsMarketQuote]) {
        update { s, _, _ in GoodsMarket.apply(&s, quotes: quotes) }
    }
}
