import Foundation
import GameCore
import Countries
import Employees
import Finance
import Businesses

public struct FinanceLine: Identifiable, Equatable, Sendable {
    public var id: String
    public var label: String
    public var amount: Double
    public var detail: String = ""
    public var share: Double = 0
}

public struct RuleLine: Identifiable, Equatable, Sendable {
    public var id: String { label }
    public var label: String
    public var value: String
}

public enum ObligationKind: String, Equatable, Sendable { case payroll, bills, tax, loan }

public struct Obligation: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var detail: String
    public var amount: Double
    public var dayNumber: Int
    public var dateText: String
    public var daysAway: Int
    public var essential: Bool
    public var companyID: Int
    public var kind: ObligationKind = .bills
}

public struct FinanceOverview: Equatable, Sendable {
    public var monthRevenue = 0.0, monthProfit = 0.0, yearRevenue = 0.0, yearProfit = 0.0, lastYearProfit = 0.0
    public var taxes: [FinanceLine] = []
    public var taxesOwed = 0.0
    public var upcoming: [Obligation] = []
    public var cashAvailable = 0.0
    public var dueWithin30Days = 0.0
    public var costsThisMonth: [FinanceLine] = []
    public var costTotalThisMonth = 0.0
    public var costsThisYear: [FinanceLine] = []
    public var costTotalThisYear = 0.0
    public var countryName = ""
    public var rules: [RuleLine] = []
    public var basis = ""
    public var licences: [FinanceLine] = []
    public var notes: [String] = []
    public var shortfall: Double { max(0, dueWithin30Days - cashAvailable) }
}

public extension GameEngine {
    static let costLabels: [(key: String, label: String)] = [
        ("cogs", "Materials and goods"), ("wages", "Wages and employer contributions"), ("rent", "Rent and premises"), ("mkt", "Marketing"),
        ("ins", "Insurance"), ("oth", "Running costs and fees"), ("dep", "Wear on equipment and vehicles"), ("int", "Interest"), ("fin", "Loan arrangement fees"), ("acc", "Bookkeeping"),
        ("fine", "Fines"), ("loss", "Refunds and losses"), ("tax", "Back taxes"),
    ]

    static func payRuns(ofCompany id: Int, after today: Int, through payday: Int) -> Int {
        guard payday > today else { return 0 }
        let first = Payday.dayNumber(week: 0, day: GameCalendar.slot(ofCompany: id))
        return (today + 1...payday).filter { (($0 - first) % 7 + 7) % 7 == 0 }.count
    }

    private func dateText(_ day: Int) -> String {
        let c = GameCalendar.civilFromDays(day)
        return "\(c.day) \(GameCalendar.monthNames[c.month - 1]) \(c.year)"
    }

    private func breakdown(_ books: [[String: Double]]) -> ([FinanceLine], Double) {
        var sums: [String: Double] = [:]
        for b in books { for (k, v) in b { sums[k, default: 0] += v } }
        let total = Self.costLabels.reduce(0) { $0 + max(0, sums[$1.key] ?? 0) }
        let lines = Self.costLabels.compactMap { c -> FinanceLine? in
            let v = sums[c.key] ?? 0
            return v > 0 ? FinanceLine(id: c.key, label: c.label, amount: v, share: total > 0 ? v / total : 0) : nil
        }.sorted { $0.amount > $1.amount }
        return (lines, total)
    }

    func financeOverview(companyID: Int? = nil) -> FinanceOverview {
        readMemo.value(stateStamp, "financeOverview|\(companyID.map(String.init) ?? "-")") { financeOverviewFresh(companyID: companyID) }
    }

    private func financeOverviewFresh(companyID: Int?) -> FinanceOverview {
        var o = FinanceOverview()
        let s = state
        let today = Payday.dayNumber(week: s.week, day: s.day)
        let cos = s.liveCompanies.filter { companyID == nil || $0.id == companyID }
        for co in cos {
            let b = co.activity
            let takings = unbookedTakings(co)
            o.monthRevenue += (b.month["rev"] ?? 0) + takings; o.monthProfit += PeriodTotals.profit(b.month) + takings
            o.yearRevenue += (b.year["rev"] ?? 0) + takings; o.yearProfit += PeriodTotals.profit(b.year) + takings
            o.lastYearProfit += PeriodTotals.profit(b.lastYear)
        }
        o.cashAvailable = max(0, s.cash)
        (o.costsThisMonth, o.costTotalThisMonth) = breakdown(cos.map { $0.activity.month })
        (o.costsThisYear, o.costTotalThisYear) = breakdown(cos.map { $0.activity.year })

        if companyID == nil {
            let tax = taxAccount
            let remaining = max(0, taxEstimate().annual - s.tax.withheld - s.tax.paidDividend - s.tax.paidGains - s.tax.paidInterest - s.tax.paidWealth)
            if remaining > 0 || tax.owed > 0 {
                o.taxes.append(FinanceLine(id: "personal", label: "Your tax", amount: tax.owed + remaining,
                                           detail: "Tax not yet paid (income tax on your profit, dividends, gains, interest, wealth). It becomes a bill at the end of each quarter; you pay it in Bank."))
                o.taxesOwed += tax.owed
            }
        }

        func add(_ id: String, _ title: String, _ detail: String, _ amount: Double, _ day: Int, kind: ObligationKind, essential: Bool, company: Int) {
            guard amount > 1 else { return }
            let day = max(day, today)
            o.upcoming.append(Obligation(id: id, title: title, detail: detail, amount: amount, dayNumber: day, dateText: dateText(day), daysAway: day - today, essential: essential, companyID: company, kind: kind))
        }
        let c = GameCalendar.civilFromDays(today)
        let monthEnd = Payday.billDate(year: c.year, month: c.month - 1)
        for co in cos {
            let cfg = Payday.config(co, today: today)
            if Payday.hasPayroll(state, co, bills: s.bills) {
                let np = Payday.nextPay(co, config: cfg, today: today)
                let est = s.bills.owed("wages", by: co.id) + context.weeklyPayroll(co, s) * Double(Self.payRuns(ofCompany: co.id, after: today, through: np))
                add("pay\(co.id)", "Next pay run · \(co.name)", "Paid on the 15th", est, np, kind: .payroll, essential: true, company: co.id)
            }
            let bills = s.bills.owed("rent", by: co.id) + s.bills.owed("other", by: co.id)
            add("bills\(co.id)", "Rent and supplier bills · \(co.name)", "Paid on the last day of the month", bills, monthEnd, kind: .bills, essential: true, company: co.id)
        }
        func loanRow(_ l: Loan, id: String) {
            let settled = Banking.instalmentSettled(l, state: s)
            let inst = Banking.instalment(of: l, state: s, context: context)
            let amount = l.kind == "start" ? l.monthlyPayment : inst.total
            let when = settled ? Payday.billDate(year: c.month == 12 ? c.year + 1 : c.year, month: c.month % 12) : monthEnd
            add(id, "Loan payment · \(l.name)", settled ? "This month's is paid; the next is at month end" : "Interest and repayment, at month end", amount, when, kind: .loan, essential: true, company: 0)
        }
        if companyID == nil { for l in s.loans where l.kind != "start" && l.balance > 1 { loanRow(l, id: "loan\(l.id)") } }
        if companyID == nil, let start = s.loans.first(where: { $0.kind == "start" && $0.balance > 1 }) { loanRow(start, id: "loan\(start.id)") }
        if companyID == nil {
            let tax = taxAccount
            if let due = tax.dueDay {
                add("taxbill", "Tax bill", tax.dueText + ", paid by you in Bank", tax.billed + tax.penalty + tax.interest, today + due - s.contractDay, kind: .tax, essential: true, company: 0)
            }
        }
        o.upcoming.sort { $0.dayNumber < $1.dayNumber }
        o.dueWithin30Days = o.upcoming.filter { $0.daysAway <= 30 }.reduce(0) { $0 + $1.amount }

        if o.shortfall > 0 { o.notes.append("The next 30 days of payments are larger than your cash. Borrow, or delay what can wait.") }
        if o.costTotalThisMonth > 0, let top = o.costsThisMonth.first, top.share > 0.5 { o.notes.append("\(top.label) is \(Figures.percent(top.share, decimals: 0)) of this month's costs.") }
        if o.monthRevenue > 0, o.monthProfit < 0 { o.notes.append("This month costs more than the company earns so far.") }
        let country = companyID.flatMap { state.company($0) }.map { context.country(of: $0, state) } ?? homeCountry
        let w = World(state: s, data: data)
        for co in cos {
            guard let bd = data.catalog[co.type] else { continue }
            let held = co.value(CompanyKey.documents)
            for id in Documents.needed(co, bd, w) {
                guard let def = Documents.definition(id, country: w.country(co), tables: data.catalog.tables) else { continue }
                let fee = Documents.cost(id, company: co, bd, w), renewal = Documents.renewalCost(id, company: co, w)
                if fee <= 0 && renewal <= 0 { continue }
                let status = held[id]["st"].string
                var detail = localized(def.issuer, companyID: co.id) + (def.weeks > 0 ? " · \(def.weeks) week\(def.weeks == 1 ? "" : "s") to process" : "")
                if renewal > 0 { detail += " · renewal \(Int(saturating: renewal.rounded()))" }
                o.licences.append(FinanceLine(id: "\(co.id)-\(id)", label: (cos.count > 1 ? co.name + ": " : "") + localized(def.name, companyID: co.id) + (status == "ok" ? " ✓" : ""), amount: fee, detail: detail))
            }
        }
        o.countryName = country.name
        func pct(_ v: Double) -> String { let p = v * 100; return p == p.rounded() ? "\(Figures.percentPoints(p, decimals: 0))" : Figures.percentPoints(p, decimals: 1) }
        o.rules = [
            RuleLine(label: "Income tax on profit", value: pct(country.profitTax)),
            RuleLine(label: "Tax on dividends", value: pct(country.dividendTax)),
            RuleLine(label: "Tax on investment gains", value: pct(country.capitalGainsTax)),
            RuleLine(label: "Tax on savings interest", value: pct(country.savingsInterestTax)),
            RuleLine(label: "Employer contributions", value: pct(country.employerSocial + country.employerPension + country.employerInjury)),
            RuleLine(label: "Employee contributions", value: pct(country.employeeSocial)),
        ]
        let b = country.pack["dataBasis"]
        o.basis = b["status"].string == "verified" ? (b["taxes"].string) : "Estimate. " + (b["taxes"].isNull ? "Rates are rounded for play and not checked against current law." : b["taxes"].string)
        o.notes.append("Tax rates and fees are game estimates for each country, not legal advice.")
        return o
    }
}
