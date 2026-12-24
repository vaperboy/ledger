import Foundation
import GameCore
import Businesses
import Countries
import Production
import PlayerMarket

extension GameState {
    func exportQuotes(_ good: GoodID, from: String, data: GameData) -> [ExportQuote] {
        let catalog = MarketCatalog(state: self, data: data)
        guard let info = catalog.production.good(good), let priceClass = GoodsMarket.rules.kinds[info.kind.rawValue] else { return [] }
        let quoted: [ExportQuote]
        if let server = TradeRoutes.serverQuotes(self, good, from: from) {
            quoted = server
        } else {
            quoted = data.countries.countries.compactMap { country -> ExportQuote? in
                guard country.code != from, let list = catalog.listPrice(good, countryCode: country.code) else { return nil }
                let price = GoodsMarket.price(self, good, countryCode: country.code, listPrice: list)
                let rate = SharedEconomy.country(self, country.code)?.fx ?? 1
                let home = SharedEconomy.country(self, from)?.fx ?? 1
                let room = GoodsMarket.householdDemand(good, countryCode: country.code, countries: data.countries) * TradeRoutes.rules.roomShare
                return TradeRoutes.quote(to: country.code, price: price * rate / home, volume: info.volume, priceClass: priceClass,
                                         distance: catalog.regions.distance(from: from, to: country.code).rawValue, room: max(1, room.rounded(.down)))
            }
        }
        return quoted.map { q in
            var left = q
            left.room = max(0, q.room - TradeRoutes.sold(self, good, to: q.to))
            return left
        }
        .sorted { ($0.net, $1.to) > ($1.net, $0.to) }
    }

    func worthwhileExports(_ good: GoodID, from: String, data: GameData) -> [ExportQuote] {
        guard TradeRoutes.sellsAbroad(self, good), let list = MarketCatalog(state: self, data: data).listPrice(good, countryCode: from) else { return [] }
        let floor = GoodsMarket.price(self, good, countryCode: from, listPrice: list) * TradeRoutes.rules.worthSelling
        return exportQuotes(good, from: from, data: data).filter { $0.net >= floor && $0.room >= 1 }
    }

    mutating func sellBest(good: GoodID, quantity: Double, countryCode: String, building: AssetRef? = nil, data: GameData, automatic: Bool) -> (units: Double, revenue: Double) {
        var left = quantity
        var total: (units: Double, revenue: Double) = (0, 0)
        func add(_ sale: (units: Double, revenue: Double)) {
            left -= sale.units
            total.units += sale.units
            total.revenue += sale.revenue
        }
        let home = MarketCatalog(state: self, data: data).listPrice(good, countryCode: countryCode)
            .map { GoodsMarket.price(self, good, countryCode: countryCode, listPrice: $0) } ?? 0
        var soldHome = false
        for quote in worthwhileExports(good, from: countryCode, data: data) where left > 0.000001 {
            if !soldHome && quote.net <= home {
                add(sellOnMarket(good: good, quantity: left, countryCode: countryCode, building: building, data: data, automatic: automatic))
                soldHome = true
            }
            if left > 0.000001 { add(sellOnMarket(good: good, quantity: left, countryCode: countryCode, building: building, data: data, automatic: automatic, export: quote)) }
        }
        if !soldHome && left > 0.000001 { add(sellOnMarket(good: good, quantity: left, countryCode: countryCode, building: building, data: data, automatic: automatic)) }
        return total
    }

    func exportRoom(_ good: GoodID, from: String, data: GameData) -> Double {
        worthwhileExports(good, from: from, data: data).reduce(0) { $0 + $1.room + TradeRoutes.sold(self, good, to: $1.to) }
    }
}

public struct ExportOfferRead: Equatable, Sendable {
    public var countryName: String
    public var left: Double
    public var days: Int
}

public extension GameEngine {
    func bestExport(_ good: GoodID, from: String? = nil) -> ExportOfferRead? {
        let code = from ?? state.homeCountryCode
        guard let best = state.exportQuotes(good, from: code, data: data).first(where: { $0.net > 0 }), let country = data.countries[best.to] else { return nil }
        return ExportOfferRead(countryName: country.name, left: best.net, days: best.days)
    }

    var unreportedExports: [(good: String, from: String, to: String, units: Double)] { TradeRoutes.unreported(state) }

    mutating func markExportsReported() {
        update { s, _, _ in TradeRoutes.markReported(&s) }
    }

    func exportQuotes(_ good: GoodID, from: String? = nil) -> [ExportQuote] {
        state.exportQuotes(good, from: from ?? state.homeCountryCode, data: data)
    }

    func sellsAbroad(_ good: GoodID) -> Bool { TradeRoutes.sellsAbroad(state, good) }

    mutating func setSellsAbroad(_ good: GoodID, _ abroad: Bool) {
        update { s, _, _ in TradeRoutes.setSellsAbroad(&s, good, abroad) }
    }

    mutating func useExportQuotes(_ quotes: JSONValue) {
        update { s, _, _ in TradeRoutes.apply(&s, quotes: quotes) }
    }
}
