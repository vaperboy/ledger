import Foundation
import GameCore
import Countries
import Employees

public struct FinanceContext: Sendable {
    public var countries: CountryBook
    public var trades: any TradeCatalogProviding
    public var lending: LendingModifiers

    public init(countries: CountryBook, trades: any TradeCatalogProviding, lending: LendingModifiers = .init()) {
        self.countries = countries
        self.trades = trades
        self.lending = lending
    }

    public func country(_ code: String, fallback: String) -> Country { countries.resolve(code, orHome: fallback) }
    public func homeCountry(_ s: GameState) -> Country { country(s.homeCountryCode, fallback: s.homeCountryCode) }
    public func country(of co: Company, _ s: GameState) -> Country { country(co.countryCode, fallback: s.homeCountryCode) }
    public func rates(_ s: GameState) -> ExchangeRates { ExchangeRates(drift: s.exchangeRates.values) }
    public func currency(_ code: String, _ s: GameState) -> Currency { Currency(country: country(code, fallback: s.homeCountryCode), rates: rates(s)) }
    public func homeCurrency(_ s: GameState) -> Currency { Currency(country: homeCountry(s), rates: rates(s)) }

    public func weeklyPayroll(_ co: Company, _ s: GameState) -> Double {
        Payroll.weeklyCost(s.payrollMembers(of: co), country: country(of: co, s))
    }

    public func weeklyHeadOfficePayroll(_ s: GameState) -> Double {
        Payroll.weeklyCost(s.headOfficeStaff(), country: homeCountry(s))
    }

    public func weeklyPayroll(_ s: GameState) -> Double {
        s.companies.filter { $0.status.isLive }.reduce(weeklyHeadOfficePayroll(s)) { $0 + weeklyPayroll($1, s) }
    }

    public func weeklyCost(_ co: Company, _ s: GameState) -> Double {
        let fixed = trades.facts(for: co.type)?.fixedWeekly ?? 0
        return CompanyFigures.weeklyCostEstimate(co, payroll: weeklyPayroll(co, s), fixedCost: fixed, weeklyRent: s.totalWeeklyRent(of: co))
    }

    public func weeklyOverheads(_ co: Company, _ s: GameState) -> Double { weeklyCost(co, s) - weeklyPayroll(co, s) }

    public func overdraftRoom(_ co: Company, _ s: GameState) -> Double {
        max(0, s.overdraftLimit)
    }
}
