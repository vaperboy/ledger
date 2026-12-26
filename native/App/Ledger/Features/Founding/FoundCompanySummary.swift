import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

struct NewCompanyDraft: Equatable {
    var tradeID: String
    var cityID: String
    var name: String
    var pick: NewCompanyPlan.Pick?
    var choices = SetupChoices()
    var sizeOverride: Double? = nil

    func size(_ e: GameEngine) -> Double? {
        sizeOverride ?? e.openingSize(tradeID: tradeID, cityID: cityID)
    }
    func plan(_ e: GameEngine) -> NewCompanyPlan? {
        guard let s = size(e) else { return nil }
        return e.newCompanyPlan(tradeID: tradeID, cityID: cityID, size: s, pick: pick, choices: choices)
    }
    func costs(_ e: GameEngine) -> StartUpCostBreakdown? {
        e.startUpCostBreakdown(tradeID: tradeID, cityID: cityID, premises: pick)
    }
    func monthly(_ e: GameEngine) -> MonthlyFixedCostEstimate? {
        e.monthlyFixedCostEstimate(tradeID: tradeID, cityID: cityID, premises: pick, team: choices.team)
    }
}

extension NewCompanyPlan {
    var payToday: Double { payNow }
}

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

struct FoundCompanySummary: ScreenSummary, @unchecked Sendable {
    var cash: Double
    var currency: Currency
    var cities: [CityChoice]
    var cityName: String
    var trades: [TradeChoice]
    var suggested: [String]
    var sectors: [String]
    var plan: NewCompanyPlan?
    var monthly: MonthlyFixedCostEstimate?
    var costs: StartUpCostBreakdown?
    var brands: Int
    var taxNote: String
    var papers: [SignedPaper] = []
    var placeRefusal: String? = nil
    var placeBlocks = false
    var crowding: TradeCrowding? = nil

    static func == (a: FoundCompanySummary, b: FoundCompanySummary) -> Bool {
        a.cash == b.cash && a.cities == b.cities && a.cityName == b.cityName && a.trades == b.trades && a.suggested == b.suggested
            && a.sectors == b.sectors && a.plan == b.plan && a.monthly == b.monthly && a.costs == b.costs && a.brands == b.brands && a.taxNote == b.taxNote && a.papers == b.papers && a.placeRefusal == b.placeRefusal && a.placeBlocks == b.placeBlocks && a.crowding == b.crowding
    }

    static func make(_ e: GameEngine, draft: NewCompanyDraft, estimates: [String: StartEstimate], reads: [String: CityCountryRead] = [:]) -> FoundCompanySummary {
        let cash: Double = Payments.liquid(e.state)
        let currency: Currency = e.homeCurrency
        let country = e.homeCountry
        let rents: [Double] = country.cities.map(\.rent)
        let lowest: Double = rents.min() ?? 0
        let highest: Double = rents.max() ?? 1
        let cities: [CityChoice] = CityTownRow.rows(e.cityTownFacts(), reads: reads).forFounding(home: e.state.homeCountryCode).map { (town: CityTownRow) -> CityChoice in
            let city = country.city(town.id)
            let word = CityChoice.rent(city?.rent ?? highest, lowest: lowest, highest: highest)
            let people: String = city.map { "\(NumberStyle.home.number($0.population * 1000, decimals: 0)) people" } ?? CityTownText.detail(town, date: BuildCityChoice.date)
            return CityChoice(id: town.id, name: town.name, detail: people, choosable: town.canSettle, rentWord: word.word, rentLevel: word.level)
        }
        let rows: [TradePickerRow] = e.tradePickerRows(cityID: draft.cityID)
        var trades: [TradeChoice] = []
        var sectors: [String] = []
        var ranked: [StartEstimate] = []
        for r in rows {
            let bd = e.data.catalog[r.tradeID]
            let choosable: Bool = r.blocked == nil && r.isFunded && r.startUpCost != nil
            let est: StartEstimate? = r.isFunded ? estimates[StartEstimator.key(e, r.tradeID, draft.cityID)] : nil
            if choosable, let est { ranked.append(est) }
            if !sectors.contains(r.sector) { sectors.append(r.sector) }
            let price: Double? = r.blocked == nil && r.startUpCost != nil ? e.openingPrice(tradeID: r.tradeID, cityID: draft.cityID) ?? r.startUpCost : r.startUpCost
            trades.append(TradeChoice(
                id: r.tradeID, name: r.name, sector: r.sector, cost: price, choosable: choosable,
                reason: reason(r, price: price, cash: cash, currency: currency), demand: r.demand,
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
        let suggested: [String] = StartWarm.suggested(ranked.sorted { $0.facts.tradeID < $1.facts.tradeID })
        let plan: NewCompanyPlan? = draft.plan(e)
        let costs: StartUpCostBreakdown? = draft.costs(e)
        let capital: String = (costs?.shareCapital ?? 0) > 0 ? " Share capital of \(currency.amount(costs?.shareCapital ?? 0)) is registered as your investment and stays in your account." : ""
        var placeRefusal: ContractRefusal? = nil
        if let pick = plan?.pick ?? draft.pick, draft.pick != nil, let size = draft.size(e) {
            placeRefusal = e.premisesChoiceRefusal(FoundingOrder(tradeID: draft.tradeID, cityID: draft.cityID, size: size, name: nil, pick: pick, choices: draft.choices))
        }
        var papers: [SignedPaper] = []
        if let size = draft.size(e), !draft.tradeID.isEmpty { papers = e.signedPapers(tradeID: draft.tradeID, cityID: draft.cityID, size: size) }
        var made = FoundCompanySummary(
            cash: cash, currency: currency, cities: cities,
            cityName: cities.first { $0.id == draft.cityID }?.name ?? "Home city",
            trades: trades, suggested: suggested, sectors: sectors, plan: plan, monthly: plan?.firstRun?.monthly ?? draft.monthly(e), costs: costs,
            brands: e.franchiseBrands().filter { $0.tradeID == draft.tradeID }.count,
            taxNote: "All your profit is taxed once, at your home country's rate." + capital)
        made.papers = papers
        if !draft.tradeID.isEmpty {
            made.crowding = e.tradeCrowding(tradeID: draft.tradeID, day: StartChoices.day(Date()))
        }
        made.placeRefusal = placeRefusal?.message
        made.placeBlocks = placeRefusal != nil && placeRefusal != .notEnoughCash
        return made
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
