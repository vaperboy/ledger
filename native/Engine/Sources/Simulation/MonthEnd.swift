import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum MonthEnd {
    public static func closeMonth(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        let co0 = s.companies[i]
        guard data.catalog[co0.type] != nil else { return }
        let w = World(state: s, data: data)
        let country = w.country(co0)
        if co0.managerID != nil, s.managerProfitShare(ofBusiness: co0.id) > 0, s.people[co0.managerID!] != nil, co0.status == .open {
            let b = co0.activity.month
            let p0 = (b["rev"] ?? 0) - PeriodTotals.expenses(b)
            if p0 > 0 {
                let x = p0 * s.managerProfitShare(ofBusiness: co0.id) * country.payrollFactor(monthlyWage: s.managerWage(ofBusiness: co0.id))
                s.bills.add("wages", by: co0.id, x)
                Payments.book(&s, companyID: co0.id, category: "wages", amount: x)
                s.companies[i].set("mgrBonusLast", jsRound(x))
            } else { s.companies[i].set("mgrBonusLast", 0) }
        }
        var co = s.companies[i]
        let month = co.activity.month
        let profit = (month["rev"] ?? 0) - PeriodTotals.expenses(month)
        if co.status != .bust {
            var activity = co.activity
            activity.closeMonth(monthIndex: GameCalendar.monthIndex(week: s.week))
            if var last = activity.history.last {
                ClawBack.mark(&last, co, state: s)
                activity.history[activity.history.count - 1] = last
            }
            co.activity = activity
        }
        if co.managerID != nil {
            let mood = co.value(CompanyKey.mood).isNull ? 60 : co.num(CompanyKey.mood)
            co.set(CompanyKey.mood, clamp(mood + (profit > 0 ? 1.5 : -2) + (60 - mood) * 0.05, 0, 100))
        }
        var monthFigures = co.activity
        monthFigures.startMonth()
        co.activity = monthFigures
        s.companies[i] = co
    }

    public static func closeMonth(_ s: inout GameState, data: GameData, context: FinanceContext) {
        for i in s.companies.indices where s.companies[i].status.isLive {
            closeMonth(&s, companyIndex: i, data: data)
        }
        s.books.closeMonth(monthIndex: GameCalendar.monthIndex(week: s.week), cash: s.cash)
        s.books.startMonth()
        FootballModel.monthly(&s)
        PersonalFinance.monthly(&s, context: context)
        PersonalFinance.withholdNow(&s, context: context)
        ProfitTax.withholdMonthly(&s, context: context)
        TaxSettlement.withholdWealthTax(&s, data: data, context: context)
        var rates = ExchangeRates(drift: s.exchangeRates.values)
        rates.monthlyDrift(book: data.countries, homeCode: s.homeCountryCode, random: &s.random)
        let euro = data.countries.countries.filter { $0.currencyCode == "EUR" }.map { $0.code }
        let homeIsEuro = euro.contains(s.homeCountryCode)
        let v: Double = homeIsEuro ? 1 : (euro.compactMap { rates.drift[$0] }.first(where: { $0 != 0 }) ?? 1)
        for k in euro { rates.drift[k] = v }
        s.exchangeRates = GameState.ExchangeDrift(rates.drift)
        Abroad.regulationMonth(&s, data: data)
    }

    public static func closeYear(_ s: inout GameState, data: GameData, context: FinanceContext) {
        for i in s.companies.indices where s.companies[i].status.isLive {
            var co = s.companies[i]
            var flags = co.value(CompanyKey.flags); flags["fraud"] = 0; co.set(CompanyKey.flags, flags)
            s.companies[i] = co
        }
        let nw = Valuation.netWorth(s, trades: data.catalog)
        let owned = s.companies.filter { $0.status != .sold }.reduce(0) { $0 + Valuation.companyValue($1, state: s, trades: data.catalog) * $1.ownership / 100 }
        PersonalFinance.yearEnd(&s, context: context, netWorth: nw.total, ownedCompanyValue: owned)
        for i in s.companies.indices where s.companies[i].status.isLive {
            var yearFigures = s.companies[i].activity
            yearFigures.startYear()
            s.companies[i].activity = yearFigures
        }
        s.books.startYear()
        s.note("New year. Annual accounts closed for all companies.", tone: "n")
        s.news("A new year begins.", tone: "n")
    }
}
