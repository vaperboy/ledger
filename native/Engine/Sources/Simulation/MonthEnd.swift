import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum MonthEnd {
    public static func taxRate(_ co: Company, _ bd: Trade, _ country: Country) -> Double {
        if bd.hasTrait("oil") { return Taxes.specialRate("oil", in: country, fallback: min(0.5, country.corporateTax + 0.2)) }
        if bd.id == "salmon" { return Taxes.specialRate("salmon", in: country, fallback: country.corporateTax) }
        if bd.hasTrait("power") { return EnergyModel.sourceIndex(co) == 1 ? Taxes.specialRate("hydro", in: country, fallback: country.corporateTax) : country.corporateTax }
        return country.corporateTax
    }

    static func accrueTax(_ s: inout GameState, companyIndex i: Int, _ bd: Trade, data: GameData) {
        var co = s.companies[i]
        let w = World(state: s, data: data)
        let rate = taxRate(co, bd, w.country(co))
        let lc0 = co.lossCarryAtYearStart ?? 0
        let ev = co.value("evade")
        let kept = ev["y"].int == GameCalendar.year(week: s.week) ? ev["c"].double + ev["l"].double : 0
        let country = w.country(co)
        let profitBeforeLosses = co.yearProfitSoFar - kept
        let used = min(lc0, Taxes.lossOffsetLimit(profit: profitBeforeLosses, in: country))
        let target = max(0, profitBeforeLosses - used) * rate
        let delta = target - co.taxAccrued
        co.taxAccrued = target
        let covered = co.yearProfitSoFar
        co.lossCarryForward = max(0, lc0 + max(0, -covered) - min(lc0, Taxes.lossOffsetLimit(profit: covered, in: country)))
        s.companies[i] = co
        if delta > 0 {
            s.bills.add("tax", by: co.id, delta)
            Payments.book(&s, companyID: co.id, category: "tax", amount: delta)
        } else if delta < 0 {
            let unpaid = min(-delta, s.bills.owed("tax", by: co.id))
            s.bills.add("tax", by: co.id, -unpaid)
            Payments.book(&s, companyID: co.id, category: "tax", amount: delta)
            let refund = jsRound(-delta - unpaid)
            if refund > 0 {
                AccountingLedger.note(category: "tax", label: "Corporate tax refund")
                Ledger.moveRaw(&s, refund, businessID: co.id)
                s.stats.taxPaid -= refund
            }
        }
    }

    static func rollLossLots(_ co: inout Company, country: Country, closingYear: Int) {
        let lc0 = co.lossCarryAtYearStart ?? 0
        let carry = co.lossCarryForward
        let covered = co.yearProfitSoFar
        let newLoss = max(0, -covered)
        var remaining = max(0, lc0 + newLoss - carry)
        var lots: [(year: Int, amount: Double)] = co.value("lossLots").array.map { ($0[0].int, $0[1].double) }
        if abs(lots.reduce(0) { $0 + $1.amount } - lc0) > 0.5 { lots = lc0 > 0 ? [(closingYear - 1, lc0)] : [] }
        lots.sort { $0.year < $1.year }
        for i in lots.indices where remaining > 0 {
            let take = min(remaining, lots[i].amount)
            lots[i].amount -= take; remaining -= take
        }
        if newLoss > 0 { lots.append((closingYear, newLoss)) }
        lots = lots.filter { $0.amount > 0.005 && (country.lossYears == 0 || closingYear - $0.year < country.lossYears) }
        co.lossCarryForward = lots.reduce(0) { $0 + $1.amount }
        co.set("lossLots", .array(lots.map { .array([.number(Double($0.year)), .number($0.amount)]) }))
    }

    @discardableResult
    static func settleTax(_ s: inout GameState, companyIndex i: Int, context: FinanceContext) -> Double {
        var co = s.companies[i]
        let owed = s.bills.owed("tax", by: co.id)
        let paid = max(0, min(owed, max(0, s.cash + context.overdraftRoom(co, s))))
        if paid > 0 {
            AccountingLedger.note(category: "tax", label: "Corporate tax")
            Ledger.moveRaw(&s, -paid, businessID: co.id)
            co = s.companies[i]
            s.bills.set("tax", by: co.id, max(0, owed - paid))
            s.stats.taxPaid += paid
        }
        co.taxPrevYear = min(co.taxPrevYear, s.bills.owed("tax", by: co.id))
        if co.taxPrevYear < 1 { co.taxDue = false }
        s.companies[i] = co
        return owed - paid
    }

    @discardableResult
    public static func closeMonth(_ s: inout GameState, companyIndex i: Int, data: GameData, context: FinanceContext) -> Bool {
        let co0 = s.companies[i]
        guard let bd = data.catalog[co0.type] else { return false }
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
        if co.status != .setup {
            if co.lossCarryAtYearStart == nil {
                co.lossCarryAtYearStart = co.lossCarryForward
                co.yearProfitSoFar = 0
                co.taxAccrued = 0
            }
            co.yearProfitSoFar += profit
            s.companies[i] = co
            accrueTax(&s, companyIndex: i, bd, data: data)
            co = s.companies[i]
        }
        s.companies[i] = co
        let unpaidTax = settleTax(&s, companyIndex: i, context: context)
        co = s.companies[i]
        let missedTax = unpaidTax > w.currency(co).scaledPrice(1500)
        if missedTax {
            s.companies[i] = co
            if s.bills.unpaidMonths == 0 {
                s.addDeskNotice("finance", company: co, data: data, title: "Could not pay all bills at \(co.name)",
                                body: "Missing \(w.currency(co).display(unpaidTax)) this month. Put money in or cut costs.")
            }
        }
        s.companies[i] = co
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
        return missedTax
    }

    public static func closeMonth(_ s: inout GameState, data: GameData, context: FinanceContext) {
        var missedTax = false
        for i in s.companies.indices where s.companies[i].status.isLive {
            if closeMonth(&s, companyIndex: i, data: data, context: context) { missedTax = true }
        }
        let strikes = data.balance.firstYear.heldStrikes(s.bills.unpaidMonths + 1, week: s.week, cap: FirstYear.heldUnpaidMonths)
        s.bills.unpaidMonths = missedTax ? strikes : 0
        s.books.closeMonth(monthIndex: GameCalendar.monthIndex(week: s.week), cash: s.cash)
        s.books.startMonth()
        FootballModel.monthly(&s)
        PersonalFinance.monthly(&s, context: context)
        PersonalFinance.withholdNow(&s, context: context)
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
        let world = World(state: s, data: data)
        let closingYear = GameCalendar.year(week: s.week)
        for i in s.companies.indices where s.companies[i].status.isLive {
            var co = s.companies[i]
            var flags = co.value(CompanyKey.flags); flags["fraud"] = 0; co.set(CompanyKey.flags, flags)
            do {
                let country = world.country(co)
                rollLossLots(&co, country: country, closingYear: closingYear)
                co.taxPrevYear = s.bills.owed("tax", by: co.id)
                co.taxDue = co.taxPrevYear >= 1
                co.taxDueWeek = s.week
                co.lossCarryAtYearStart = co.lossCarryForward
                co.yearProfitSoFar = 0
                co.taxAccrued = 0
            }
            s.companies[i] = co
        }
        let nw = Valuation.netWorth(s, trades: data.catalog)
        let owned = s.companies.filter { $0.status != .sold }.reduce(0) { $0 + Valuation.companyValue($1, state: s, trades: data.catalog) * $1.ownership / 100 }
        PersonalFinance.yearEnd(&s, context: context, netWorth: nw.total, ownedCompanyValue: owned)
        for i in s.companies.indices where s.companies[i].status.isLive {
            var yearFigures = s.companies[i].activity
            yearFigures.startYear()
            s.companies[i].activity = yearFigures
            settleTax(&s, companyIndex: i, context: context)
        }
        s.books.startYear()
        s.note("New year. Annual accounts closed for all companies.", tone: "n")
        s.news("A new year begins.", tone: "n")
    }
}
