import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum PetroleumTax {
    static let key = "ptax"

    public static func totalRate(_ s: GameState, _ co: Company, data: GameData) -> Double {
        let home = data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode).profitTax
        guard SpecialRules.values.petroleumTax, co.type == "oilgas" else { return home }
        let country = data.countries.resolve(co.countryCode, orHome: s.homeCountryCode)
        return max(home, country.pack["tax"]["special"]["oil"].double)
    }

    public static func extraRate(_ s: GameState, _ co: Company, data: GameData) -> Double {
        max(0, totalRate(s, co, data: data) - data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode).profitTax)
    }

    static func closeMonth(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        var co = s.companies[i]
        guard co.type == "oilgas" else { return }
        let rate = extraRate(s, co, data: data)
        if rate > 0 {
            let profit = PeriodTotals.profit(co.activity.month)
            let carried = co.value(key)["loss"].double
            let taxable = max(0, profit - carried)
            co.set(key, .object(["loss": .number(max(0, carried - profit)), "paid": .number(co.value(key)["paid"].double + jsRound(taxable * rate))]))
            TaxBills.accrue(&s, jsRound(taxable * rate))
        }
        s.companies[i] = co
    }
}
