import Foundation
import GameCore
import Countries
import Employees

extension Wages {
    public static func pricesAndDemand(country code: String, state s: GameState) -> Double {
        let demand = SharedEconomy.demand(s, countryCode: code)
        return s.economy.inflationIndex * SharedEconomy.wageIndex(s, countryCode: code) * (1 + 0.03 * max(0, demand - 1) * 4)
    }

    public static func market(role: String, company co: Company?, state s: GameState, data: GameData) -> Double {
        let w = World(state: s, data: data)
        let base = w.catalog.tables.roles[role]?.baseMonthlyWage ?? ReferenceEconomy.medianWage
        let country = co.map { w.country($0) } ?? w.countries[s.homeCountryCode]!
        let cityWage = co.flatMap { w.city($0) }?.wage ?? 1
        let currency = Currency(country: country, rates: w.rates)
        let economy = s.economy
        let demand = SharedEconomy.demand(s, countryCode: country.code)
        let scarcity = SharedEconomy.wageIndex(s, countryCode: country.code)
        let raw = roundTo(base * cityWage * economy.inflationIndex * scarcity * (1 + 0.03 * max(0, demand - 1) * 4), step: 100)
        var v = Currency.nicePrice(raw / currency.rate) * currency.rate
        let f = paySpread(baseMonthlyWage: base, country: country)
        if f != 1 {
            let r2 = roundTo(v * f, step: 100)
            v = Currency.nicePrice(r2 / currency.rate) * currency.rate
        }
        let pressure = co.map { JobMarket.demand(role: role, company: $0, state: s) } ?? 1
        let asked = pressure > 1 ? roundTo(v * pressure, step: 100) : v
        return max(asked, leastPay(country: country, state: s, rates: w.rates))
    }

    public static func leastPay(country: Country, state s: GameState, rates: ExchangeRates) -> Double {
        let rate = Currency(country: country, rates: rates).rate
        return LabourRules(country: country).minimumMonthly(hours: StaffModel.fullWeekHours, rate: rate, inflationIndex: s.economy.inflationIndex).rounded(.up)
    }
}
