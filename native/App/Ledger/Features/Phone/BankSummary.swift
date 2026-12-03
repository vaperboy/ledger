import Foundation
import GameCore
import Countries
import Simulation

struct BankChooserRow: Equatable, Sendable, Identifiable {
    var id: BankAccountID
    var name: String
    var subtitle: String
    var balance: Double
    var currency: Currency
    var isPersonal: Bool

    static func == (a: BankChooserRow, b: BankChooserRow) -> Bool {
        a.id == b.id && a.name == b.name && a.subtitle == b.subtitle && a.balance == b.balance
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
                                       balance: p.balance, currency: e.homeCurrency, isPersonal: true))
        }
        for r in e.bankCompanyAccounts() {
            let currency: Currency = e.state.company(r.id.companyID).map { (c: Company) -> Currency in e.currency(for: c) } ?? e.homeCurrency
            rows.append(BankChooserRow(id: r.id, name: r.name, subtitle: loanLine(r.loanCount, fallback: "Company account"),
                                       balance: r.balance, currency: currency, isPersonal: false))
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
    var balance: Double
    var overdraftLimit: Double
    var overdraftUsed: Double
    var chart: [Double]
    var chartLabels: [String]
    var chartValueLabels: [String]
    var dueWithin30Days: Double
    var covered: Bool
    var investments: Double
    var fundBalance: Double?
    var weekIn: Double
    var weekOut: Double
    var nextBillTitle: String?
    var nextBillAmount: Double
    var nextBillDate: String

    static func == (a: BankHomeSummary, b: BankHomeSummary) -> Bool {
        a.isOpen == b.isOpen && a.title == b.title && a.isPersonal == b.isPersonal
            && a.currency.country.currencyCode == b.currency.country.currencyCode && a.currency.rate == b.currency.rate
            && a.balance == b.balance && a.overdraftLimit == b.overdraftLimit && a.overdraftUsed == b.overdraftUsed
            && a.chart == b.chart && a.chartLabels == b.chartLabels && a.chartValueLabels == b.chartValueLabels
            && a.dueWithin30Days == b.dueWithin30Days && a.covered == b.covered && a.investments == b.investments
            && a.fundBalance == b.fundBalance && a.weekIn == b.weekIn && a.weekOut == b.weekOut
            && a.nextBillTitle == b.nextBillTitle && a.nextBillAmount == b.nextBillAmount && a.nextBillDate == b.nextBillDate
    }

    static func make(_ e: GameEngine, account: BankAccountID) -> BankHomeSummary {
        let detail = e.bankAccount(account)
        let currency: Currency = e.state.company(account.companyID).map { (c: Company) -> Currency in e.currency(for: c) } ?? e.homeCurrency
        var points: [(week: Int, day: Int, value: Double)] = []
        var weekIn = 0.0
        var weekOut = 0.0
        let today = e.state.week * 7 + e.state.day
        if case .company(let companyID) = account {
            var seenWeeks = Set<Int>()
            for m in e.companyMovements(companyID: companyID) {
                if m.week >= e.state.week { if m.amount >= 0 { weekIn += m.amount } else { weekOut -= m.amount } }
                guard let after = m.balanceAfter, points.count < 30, seenWeeks.insert(m.week).inserted else { continue }
                points.append((m.week, 0, after))
            }
        } else {
            var seen = Set<Int>()
            for line in e.state.statement {
                let key = line.week * 7 + line.day
                if seen.insert(key).inserted, points.count < 30 { points.append((line.week, line.day, line.balanceAfter)) }
            }
            for line in e.state.statement where line.week * 7 + line.day > today - 7 {
                if line.amount >= 0 { weekIn += line.amount } else { weekOut -= line.amount }
            }
        }
        points.reverse()
        let values = points.map { $0.value }
        let n = values.count
        var labels: [String] = []
        if n > 0 {
            for i in [0, n / 3, 2 * n / 3, n - 1] {
                labels.append(i == n - 1 ? "Today" : GameCalendar.dateString(week: points[i].week, dayOffset: points[i].day))
            }
        }
        var valueLabels: [String] = []
        if let lo = values.min(), let hi = values.max(), n >= 2 {
            let pad = max(hi - lo, abs(hi) * 0.002, 1) * 0.08
            let top = hi + pad
            let step = (hi - lo + 2 * pad) / 3
            valueLabels = (0..<4).map { (i: Int) -> String in currency.short(top - step * Double(i)) }
        }
        let accounts = e.bankAccounts()
        let bill = account == .personal ? e.financeOverview().upcoming.first { $0.amount > 0 } : nil
        return BankHomeSummary(
            isOpen: detail != nil, title: account == .personal ? "Personal" : (detail?.name ?? ""), isPersonal: account == .personal, currency: currency,
            balance: detail?.balance ?? 0, overdraftLimit: detail?.overdraftLimit ?? 0, overdraftUsed: detail?.overdraftUsed ?? 0,
            chart: values, chartLabels: labels, chartValueLabels: valueLabels,
            dueWithin30Days: accounts.dueWithin30Days, covered: accounts.isCovered,
            investments: accounts.rows.first { $0.kind == .investments }?.balance ?? 0,
            fundBalance: e.fundManager?.balance, weekIn: weekIn, weekOut: weekOut,
            nextBillTitle: bill?.title, nextBillAmount: bill?.amount ?? 0, nextBillDate: bill?.dateText ?? "")
    }
}

@MainActor @Observable
final class BankDisplay {
    static let shared = BankDisplay()
    var heldBalance: Double?
}
