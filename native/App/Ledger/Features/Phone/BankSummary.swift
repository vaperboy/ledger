import Foundation
import GameCore
import Countries
import Simulation

struct BankChooserRow: Equatable, Sendable, Identifiable {
    var id: BankAccountID
    var name: String
    var subtitle: String
    var figure: Double
    var currency: Currency
    var isPersonal: Bool

    static func == (a: BankChooserRow, b: BankChooserRow) -> Bool {
        a.id == b.id && a.name == b.name && a.subtitle == b.subtitle && a.figure == b.figure
            && a.currency.country.currencyCode == b.currency.country.currencyCode && a.currency.rate == b.currency.rate && a.isPersonal == b.isPersonal
    }
}

struct BankChooserSummary: ScreenSummary {
    var rows: [BankChooserRow]

    static func make(_ e: GameEngine) -> BankChooserSummary {
        let personal: BankAccountRow? = e.bankAccounts().rows.first { (r: BankAccountRow) -> Bool in r.kind == .personal }
        var rows: [BankChooserRow] = []
        if let p = personal {
            rows.append(BankChooserRow(id: p.id, name: "Personal", subtitle: loanLine(p.loanCount, fallback: e.state.player.name),
                                       figure: p.balance, currency: e.homeCurrency, isPersonal: true))
        }
        for r in e.bankCompanyAccounts() {
            let currency: Currency = e.state.company(r.id.companyID).map { (c: Company) -> Currency in e.currency(for: c) } ?? e.homeCurrency
            let result: Double = e.financeOverview(companyID: r.id.companyID).monthProfit
            let resultWord: String = result < 0 ? "Loss this month" : "Profit this month"
            rows.append(BankChooserRow(id: r.id, name: r.name, subtitle: r.loanCount == 0 ? resultWord : resultWord + " \u{00B7} " + loanLine(r.loanCount, fallback: ""),
                                       figure: result, currency: currency, isPersonal: false))
        }
        return BankChooserSummary(rows: rows)
    }

    private static func loanLine(_ count: Int, fallback: String) -> String {
        count == 0 ? fallback : (count == 1 ? "1 loan" : "\(count) loans")
    }
}

extension BankAccountID {
    var companyID: Int {
        if case .company(let id) = self { return id }
        return 0
    }
}

struct BankHomeSummary: ScreenSummary {
    var isOpen: Bool
    var title: String
    var isPersonal: Bool
    var currency: Currency
    var heroLabel: String
    var heroAmount: Double
    var heroIsResult: Bool
    var balance: Double
    var balanceChange: Double?
    var overdraftLimit: Double
    var overdraftUsed: Double
    var chart: [Double]
    var chartLabels: [String]
    var chartValueLabels: [String]
    var dueWithin30Days: Double
    var covered: Bool
    var investments: Double
    var fundBalance: Double?
    var period: String
    var moneyIn: Double
    var moneyOut: Double
    var nextBillTitle: String?
    var nextBillAmount: Double
    var nextBillDate: String

    static func == (a: BankHomeSummary, b: BankHomeSummary) -> Bool {
        a.isOpen == b.isOpen && a.title == b.title && a.isPersonal == b.isPersonal
            && a.currency.country.currencyCode == b.currency.country.currencyCode && a.currency.rate == b.currency.rate
            && a.heroLabel == b.heroLabel && a.heroAmount == b.heroAmount && a.heroIsResult == b.heroIsResult
            && a.balance == b.balance && a.balanceChange == b.balanceChange
            && a.overdraftLimit == b.overdraftLimit && a.overdraftUsed == b.overdraftUsed
            && a.chart == b.chart && a.chartLabels == b.chartLabels && a.chartValueLabels == b.chartValueLabels
            && a.dueWithin30Days == b.dueWithin30Days && a.covered == b.covered && a.investments == b.investments
            && a.fundBalance == b.fundBalance && a.period == b.period && a.moneyIn == b.moneyIn && a.moneyOut == b.moneyOut
            && a.nextBillTitle == b.nextBillTitle && a.nextBillAmount == b.nextBillAmount && a.nextBillDate == b.nextBillDate
    }

    static func make(_ e: GameEngine, account: BankAccountID) -> BankHomeSummary {
        let detail = e.bankAccount(account)
        let currency: Currency = e.state.company(account.companyID).map { (c: Company) -> Currency in e.currency(for: c) } ?? e.homeCurrency
        let accounts = e.bankAccounts()
        let investments: Double = accounts.rows.first { (r: BankAccountRow) -> Bool in r.kind == .investments }?.balance ?? 0
        var summary = BankHomeSummary(
            isOpen: detail != nil, title: account == .personal ? "Personal" : (detail?.name ?? ""), isPersonal: account == .personal, currency: currency,
            heroLabel: "", heroAmount: 0, heroIsResult: false, balance: detail?.balance ?? 0, balanceChange: detail?.monthChange, overdraftLimit: detail?.overdraftLimit ?? 0, overdraftUsed: detail?.overdraftUsed ?? 0,
            chart: [], chartLabels: [], chartValueLabels: [], dueWithin30Days: accounts.dueWithin30Days, covered: accounts.isCovered,
            investments: investments, fundBalance: e.fundManager?.balance, period: "week", moneyIn: 0, moneyOut: 0,
            nextBillTitle: nil, nextBillAmount: 0, nextBillDate: "")
        if case .company(let companyID) = account {
            summary.fillCompany(e, companyID: companyID)
        } else {
            summary.fillPersonal(e, balance: detail?.balance ?? 0)
        }
        return summary
    }

    private mutating func fillPersonal(_ e: GameEngine, balance: Double) {
        heroLabel = balance < 0 ? "Overdrawn" : "Balance"
        heroAmount = balance
        let today = e.state.week * 7 + e.state.day
        var points: [(week: Int, day: Int, value: Double)] = []
        var seen = Set<Int>()
        for line in e.state.statement {
            let key = line.week * 7 + line.day
            if seen.insert(key).inserted, points.count < 30 { points.append((line.week, line.day, line.balanceAfter)) }
        }
        for line in e.state.statement where line.week * 7 + line.day > today - 7 {
            if line.amount >= 0 { moneyIn += line.amount } else { moneyOut -= line.amount }
        }
        points.reverse()
        chart = points.map { $0.value }
        chartLabels = Self.labelIndices(points.count).map { (i: Int) -> String in
            i == points.count - 1 ? "Today" : Self.dayLabel(week: points[i].week, day: points[i].day)
        }
        chartValueLabels = Self.valueLabels(chart, currency)
        let bill = e.financeOverview().upcoming.first { (o: Obligation) -> Bool in o.companyID == 0 && o.amount > 0 }
        nextBillTitle = bill?.title
        nextBillAmount = bill?.amount ?? 0
        nextBillDate = bill?.dateText ?? ""
    }

    private mutating func fillCompany(_ e: GameEngine, companyID: Int) {
        guard let co = e.state.company(companyID) else { return }
        let f = e.financeOverview(companyID: companyID)
        period = "month"
        heroAmount = f.monthProfit
        heroLabel = f.monthProfit < 0 ? "Loss this month" : "Profit this month"
        heroIsResult = true
        moneyIn = f.monthRevenue
        moneyOut = max(0, f.monthRevenue - f.monthProfit)
        let thisMonth = GameCalendar.monthIndex(week: e.state.week)
        var months: [(index: Int, value: Double)] = co.monthlyHistory.suffix(11).map { (r: MonthRecord) -> (index: Int, value: Double) in (r.monthIndex, r.profit) }
        if months.last?.index != thisMonth { months.append((thisMonth, f.monthProfit)) }
        chart = months.map { $0.value }
        chartLabels = Self.labelIndices(months.count).map { (i: Int) -> String in
            i == months.count - 1 ? "Now" : GameCalendar.monthNames[((months[i].index % 12) + 12) % 12]
        }
        chartValueLabels = chart.count < 2 ? [] : Self.valueLabels(chart + [0], currency)
    }

    private static func labelIndices(_ n: Int) -> [Int] {
        n < 2 ? [] : Array(Set([0, n / 3, 2 * n / 3, n - 1])).sorted()
    }

    private static func dayLabel(week: Int, day: Int) -> String {
        let d = GameCalendar.date(week: week, dayOffset: day)
        return "\(d.day) \(GameCalendar.monthNames[d.month])"
    }

    private static func valueLabels(_ values: [Double], _ currency: Currency) -> [String] {
        guard let lo = values.min(), let hi = values.max(), values.count >= 2 else { return [] }
        let pad = max(hi - lo, abs(hi) * 0.002, 1) * 0.08
        let step = (hi - lo + 2 * pad) / 3
        let ticks = (0..<4).map { (i: Int) -> Double in hi + pad - step * Double(i) }
        let short = ticks.map { (v: Double) -> String in currency.short(v) }
        if Set(short).count == short.count { return short }
        var seen = Set<String>()
        return ticks.map { (v: Double) -> String in
            let text = currency.display(v)
            return seen.insert(text).inserted ? text : ""
        }
    }
}

@MainActor @Observable
final class BankDisplay {
    static let shared = BankDisplay()
    var heldBalance: Double?
}
