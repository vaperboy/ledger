import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct AbroadRequirement: Equatable, Sendable, Identifiable {
    public enum Kind: String, Equatable, Sendable { case reputation, money, desk }
    public var kind: Kind
    public var met: Bool
    public var have: Double
    public var need: Double
    public var id: String { kind.rawValue }
}

public struct AbroadFacts: Equatable, Sendable {
    public var profitTax: Double
    public var payThere: Double
    public var payHome: Double
    public var currencyCode: String
    public var homeCurrencyCode: String
    public var requirements: [AbroadRequirement]
}

public struct AbroadComparison: Equatable, Sendable {
    public var weeklyHome: Double
    public var weeklyThere: Double
}

public struct AbroadTrial: @unchecked Sendable {
    var home: StartSimulationJob
    var there: StartSimulationJob

    public func weeklyHome() -> Double { Self.average(home.run()) }
    public func weeklyThere() -> Double { Self.average(there.run()) }

    public func run() -> AbroadComparison { AbroadComparison(weeklyHome: weeklyHome(), weeklyThere: weeklyThere()) }

    static func average(_ runs: StartRuns) -> Double {
        runs.runs.isEmpty ? 0 : runs.runs.reduce(0) { $0 + $1.weeklyRate } / Double(runs.runs.count)
    }
}

public extension GameEngine {
    func abroadFacts(companyID: Int, countryCode: String) -> AbroadFacts? {
        guard let co = state.company(companyID), let country = data.countries[countryCode] else { return nil }
        let home = homeCountry
        let currency = context.currency(countryCode, state)
        let homeCurrencyNow = homeCurrency
        let payThere = country.medianMonthlyWage * currency.rate
        let payHome = home.medianMonthlyWage * homeCurrencyNow.rate
        let option = abroadOptions(companyID: companyID).first { $0.countryCode == countryCode }
        let reserve = max(country.shareCapitalMinimum, currency.scaledPrice(50000))
        let deposit: Double
        switch quoteExpansionContract(companyID: companyID, countryCode: countryCode) {
        case .success(let quote): deposit = quote.deposit
        case .failure: deposit = option?.estimatedStartCost ?? 0
        }
        let requirements: [AbroadRequirement] = [
            AbroadRequirement(kind: .reputation, met: co.reputation >= Abroad.minimumReputation, have: co.reputation, need: Abroad.minimumReputation),
            AbroadRequirement(kind: .money, met: state.cash >= deposit + reserve, have: state.cash, need: deposit + reserve),
            AbroadRequirement(kind: .desk, met: option?.hasDesk ?? false, have: (option?.hasDesk ?? false) ? 1 : 0, need: 1),
        ]
        return AbroadFacts(profitTax: ProfitTax.rate(in: home), payThere: payThere, payHome: payHome,
                           currencyCode: country.currencyCode, homeCurrencyCode: home.currencyCode, requirements: requirements)
    }

    func abroadTrial(companyID: Int, countryCode: String) -> AbroadTrial? {
        guard let co = state.company(companyID), let there = data.countries[countryCode], let city = there.cities.first else { return nil }
        func job(_ cityID: String, _ code: String) -> StartSimulationJob? {
            guard let estimate = CompanySetup.estimate(tradeID: co.type, cityID: cityID, size: co.size, countryCode: code, state: state, data: data) else { return nil }
            return StartSimulationJob(state: state, data: data, events: events, marketing: marketing, tradeID: co.type, cityID: cityID, size: co.size,
                                      invest: estimate.total, pick: nil, choices: suggestedChoices(tradeID: co.type, cityID: co.cityID, size: co.size), countryCode: code)
        }
        guard let home = job(co.cityID, co.countryCode), let away = job(city.id, countryCode) else { return nil }
        return AbroadTrial(home: home, there: away)
    }
}
