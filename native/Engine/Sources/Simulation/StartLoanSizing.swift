import Foundation
import GameCore
import Countries
import Finance
import Businesses

enum StartLoanSizing {
    static let tradesTheLoanMustCarry = 8

    static func loan(base: Double, state s: GameState, country: Country, data: GameData, currency: Currency) -> Double {
        var probe = s
        probe.cash += Double(Int32.max)
        let city = country.city(s.player.cityID) ?? country.cities[0]
        let minimums: [Double] = data.catalog.all.compactMap { t in
            guard SpecialFamilies.isStartable(t), !t.hasTrait("added"), CompanySetup.banReason(t.id, country: country) == nil, TradeUnlocks.refusal(t, s) == nil else { return nil }
            return CompanySetup.estimate(tradeID: t.id, cityID: city.id, size: t.minSize, countryCode: country.code, state: probe, data: data)?.minimumToOpen
        }.sorted()
        guard minimums.count >= tradesTheLoanMustCarry else { return base }
        return max(base, currency.tidy(minimums[tradesTheLoanMustCarry - 1] * 1.02))
    }

    static func raise(_ s: inout GameState, to loan: Double, country: Country) {
        guard let i = s.loans.firstIndex(where: { $0.kind == "start" }), loan > s.loans[i].balance else { return }
        let extra = loan - s.loans[i].balance
        s.loans[i].balance = loan
        if s.loans[i].originalAmount > 0 { s.loans[i].originalAmount += extra }
        s.loans[i].monthlyPayment = Banking.payment(principal: loan, margin: Banking.startLoanMargin, months: Double(country.startLoanTermMonths), state: s)
        s.cash += extra
        s.openingCash += extra
    }
}
