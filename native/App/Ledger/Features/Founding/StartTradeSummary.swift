import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct CityChoice: Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var detail: String = ""
    var choosable = true
    var rentWord = ""
    var rentLevel = 0

    static func rent(_ rent: Double, lowest: Double, highest: Double) -> (word: String, level: Int) {
        if rent >= highest { return ("Highest rent", 1) }
        if rent <= lowest { return ("Lowest rent", -1) }
        if rent >= highest * 0.8 { return ("High rent", 1) }
        if rent >= highest * 0.7 { return ("Usual rent", 0) }
        return ("Low rent", -1)
    }

    var rentTone: Color { rentLevel > 0 ? MB.caution : rentLevel < 0 ? MB.gain : MB.ink }
}

struct TradeChoice: Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var sector: String
    var cost: Double?
    var choosable: Bool
    var reason: String?
    var demand: DemandLevel
    var payback: String?
    var paybackHigh: Int?
    var pill: StartEstimate.Pill?
    var handsOff: Bool
    var needsSkill: Bool
    var lowCost: Bool
    var premisesKey: String
}

struct StartTradeSummary: ScreenSummary, @unchecked Sendable {
    var cash: Double
    var currency: Currency
    var cities: [CityChoice]
    var cityName: String
    var trades: [TradeChoice]
    var suggested: [String]
    var sectors: [String]
    var quotes: [String: RegistrationQuote] = [:]

    static func make(_ e: GameEngine, cityID: String, starts: [String], estimates: [String: StartEstimate], reads: [String: CityCountryRead] = [:]) -> StartTradeSummary {
        let cash: Double = Payments.liquid(e.state)
        let currency: Currency = e.homeCurrency
        let country = e.homeCountry
        let first: Bool = e.nextCompanyIsFirst
        let rents: [Double] = country.cities.map(\.rent)
        let lowest: Double = rents.min() ?? 0
        let highest: Double = rents.max() ?? 1
        let cities: [CityChoice] = CityTownRow.rows(e.cityTownFacts(), reads: reads).forFounding(home: e.state.homeCountryCode).map { (town: CityTownRow) -> CityChoice in
            let city = country.city(town.id)
            let word = CityChoice.rent(city?.rent ?? highest, lowest: lowest, highest: highest)
            let people: String = city.map { "\(NumberStyle.home.number($0.population * 1000, decimals: 0)) people" } ?? CityTownText.detail(town, date: BuildCityChoice.date)
            return CityChoice(id: town.id, name: town.name, detail: people, choosable: town.canSettle, rentWord: word.word, rentLevel: word.level)
        }
        var trades: [TradeChoice] = []
        var sectors: [String] = []
        var ranked: [StartEstimate] = []
        for r in e.tradePickerRows(cityID: cityID) {
            let bd = e.data.catalog[r.tradeID]
            let choosable: Bool = r.blocked == nil && r.startUpCost != nil && (!first || r.isFunded)
            let est: StartEstimate? = r.isFunded ? estimates[StartEstimator.key(e, r.tradeID, cityID)] : nil
            if choosable, let est { ranked.append(est) }
            if !sectors.contains(r.sector) { sectors.append(r.sector) }
            trades.append(TradeChoice(
                id: r.tradeID, name: r.name, sector: r.sector, cost: r.startUpCost, choosable: choosable,
                reason: reason(r, price: r.startUpCost, cash: cash, currency: currency), demand: r.demand,
                payback: est.map { StartText.weeks($0.paybackLow, $0.paybackHigh) }, paybackHigh: est?.paybackHigh,
                pill: est?.pill, handsOff: bd?.isHandsOff ?? false, needsSkill: bd?.needsOwnerSkill ?? false,
                lowCost: false,
                premisesKey: ArtLibrary.premisesKey(kind: bd?.premisesKind, squareMetres: bd?.premisesM2, variant: 0)))
        }
        let prices: [Double] = trades.filter(\.choosable).compactMap(\.cost).sorted()
        if !prices.isEmpty {
            let lowTop: Double = prices[(prices.count - 1) / 3]
            for i in trades.indices { trades[i].lowCost = trades[i].choosable && (trades[i].cost ?? .infinity) <= lowTop }
        }
        var quotes: [String: RegistrationQuote] = [:]
        for id in starts { if let q = e.registrationQuote(tradeID: id, cityID: cityID) { quotes[id] = q } }
        return StartTradeSummary(cash: cash, currency: currency, cities: cities, cityName: cities.first { $0.id == cityID }?.name ?? "Home city",
                                 trades: trades, suggested: StartWarm.suggested(ranked.sorted { $0.facts.tradeID < $1.facts.tradeID }), sectors: sectors, quotes: quotes)
    }

    private static func reason(_ r: TradePickerRow, price: Double?, cash: Double, currency: Currency) -> String? {
        if let b = r.blocked { return b }
        guard let c = price else { return "Cannot be priced here." }
        if !r.isFunded {
            let short: Double = max(0, (r.minimumCost ?? c) - cash)
            return "Needs \(currency.amount(short)) more"
        }
        if cash < c { return "Recommended \(currency.amount(c)); you can start with less" }
        return nil
    }
}
