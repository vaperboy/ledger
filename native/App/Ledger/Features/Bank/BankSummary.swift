import Foundation
import GameCore
import Countries
import Finance
import Simulation

struct BankHomeSummary: ScreenSummary {
    var isOpen: Bool
    var currency: Currency
    var balance: Double
    var balanceChange: Double?
    var overdraftLimit: Double
    var overdraftUsed: Double
    var chart: [Double]
    var chartLabels: [String]
    var chartDates: [String]
    var chartPointTexts: [String]
    var dueWithin30Days: Double
    var covered: Bool
    var investments: Double
    var fundBalance: Double?
    var moneyIn: Double
    var moneyOut: Double
    var nextBillTitle: String?
    var nextBillAmount: Double
    var nextBillDate: String
    var debt: HomeDebtSummary?
    var taxBill: Double = 0
    var taxBillText: String = ""
    var taxBillLate = false
    var creditWord: String = ""

    static func == (a: BankHomeSummary, b: BankHomeSummary) -> Bool {
        a.isOpen == b.isOpen
            && a.currency.country.currencyCode == b.currency.country.currencyCode && a.currency.rate == b.currency.rate
            && a.balance == b.balance && a.balanceChange == b.balanceChange
            && a.overdraftLimit == b.overdraftLimit && a.overdraftUsed == b.overdraftUsed
            && a.chart == b.chart && a.chartLabels == b.chartLabels && a.chartDates == b.chartDates && a.chartPointTexts == b.chartPointTexts
            && a.dueWithin30Days == b.dueWithin30Days && a.covered == b.covered && a.investments == b.investments
            && a.fundBalance == b.fundBalance && a.moneyIn == b.moneyIn && a.moneyOut == b.moneyOut
            && a.creditWord == b.creditWord && a.taxBill == b.taxBill && a.taxBillText == b.taxBillText && a.taxBillLate == b.taxBillLate
            && a.debt == b.debt && a.nextBillTitle == b.nextBillTitle && a.nextBillAmount == b.nextBillAmount && a.nextBillDate == b.nextBillDate
    }

    static func make(_ e: GameEngine) -> BankHomeSummary {
        let detail = e.bankAccount(.personal)
        let accounts = e.bankAccounts()
        let investments: Double = accounts.rows.first { (r: BankAccountRow) -> Bool in r.kind == .investments }?.balance ?? 0
        var summary = BankHomeSummary(
            isOpen: detail != nil, currency: e.homeCurrency,
            balance: detail?.balance ?? 0, balanceChange: detail?.monthChange, overdraftLimit: detail?.overdraftLimit ?? 0, overdraftUsed: detail?.overdraftUsed ?? 0,
            chart: [], chartLabels: [], chartDates: [], chartPointTexts: [], dueWithin30Days: accounts.dueWithin30Days, covered: accounts.isCovered,
            investments: investments, fundBalance: e.fundManager?.balance, moneyIn: 0, moneyOut: 0,
            nextBillTitle: nil, nextBillAmount: 0, nextBillDate: "", debt: HomeDebtSummary.make(e))
        summary.fill(e)
        return summary
    }

    private mutating func fill(_ e: GameEngine) {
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
        chartDates = points.indices.map { (i: Int) -> String in
            i == points.count - 1 ? "Today" : Self.dayLabel(week: points[i].week, day: points[i].day)
        }
        chartPointTexts = zip(chartDates, chart).map { (p: (String, Double)) -> String in "\(p.0), \(currency.amount(p.1))" }
        let bill = e.financeOverview().upcoming.first { (o: Obligation) -> Bool in o.amount > 0 }
        let tax = e.taxAccount
        creditWord = Banking.creditWord(e.state.credit)
        taxBill = tax.bill
        taxBillText = tax.dueText
        taxBillLate = tax.isLate
        nextBillTitle = bill?.title
        nextBillAmount = bill?.amount ?? 0
        nextBillDate = bill?.dateText ?? ""
    }

    private static func labelIndices(_ n: Int) -> [Int] {
        n < 2 ? [] : Array(Set([0, n / 3, 2 * n / 3, n - 1])).sorted()
    }

    private static func dayLabel(week: Int, day: Int) -> String {
        let d = GameCalendar.date(week: week, dayOffset: day)
        return "\(d.day) \(GameCalendar.monthNames[d.month])"
    }
}

@MainActor @Observable
final class BankDisplay {
    static let shared = BankDisplay()
    var heldBalance: Double?
}
