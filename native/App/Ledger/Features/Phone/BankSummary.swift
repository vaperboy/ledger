import Foundation
import GameCore
import Countries
import Simulation

struct BankHomeSummary: ScreenSummary {
    var isOpen: Bool
    var currency: Currency
    var holder: String
    var lastFour: String
    var balance: Double
    var available: Double
    var overdraftLimit: Double
    var overdraftUsed: Double
    var monthChange: Double?
    var chart: [Double]
    var chartLabels: [String]
    var chartRange: ClosedRange<Double>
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
        a.isOpen == b.isOpen && a.currency.country.currencyCode == b.currency.country.currencyCode && a.currency.rate == b.currency.rate
            && a.holder == b.holder && a.lastFour == b.lastFour && a.balance == b.balance && a.available == b.available
            && a.overdraftLimit == b.overdraftLimit && a.overdraftUsed == b.overdraftUsed && a.monthChange == b.monthChange
            && a.chart == b.chart && a.chartLabels == b.chartLabels && a.chartRange == b.chartRange
            && a.dueWithin30Days == b.dueWithin30Days && a.covered == b.covered && a.investments == b.investments
            && a.fundBalance == b.fundBalance && a.weekIn == b.weekIn && a.weekOut == b.weekOut
            && a.nextBillTitle == b.nextBillTitle && a.nextBillAmount == b.nextBillAmount && a.nextBillDate == b.nextBillDate
    }

    static func make(_ e: GameEngine) -> BankHomeSummary {
        let detail = e.bankAccount(.personal)
        let accounts = e.bankAccounts()
        var seen = Set<Int>()
        var points: [(week: Int, day: Int, value: Double)] = []
        for line in e.state.statement {
            let key = line.week * 7 + line.day
            if seen.insert(key).inserted {
                points.append((line.week, line.day, line.balanceAfter))
                if points.count == 30 { break }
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
        let lo = values.min() ?? 0
        let hi = values.max() ?? 0
        let pad = hi > lo ? (hi - lo) * 0.02 : 1
        let today = e.state.week * 7 + e.state.day
        var weekIn = 0.0
        var weekOut = 0.0
        for line in e.state.statement where line.week * 7 + line.day > today - 7 {
            if line.amount >= 0 { weekIn += line.amount } else { weekOut -= line.amount }
        }
        let bill = e.financeOverview().upcoming.first { $0.amount > 0 }
        let name = e.state.player.name
        let digits = name.unicodeScalars.reduce(1237) { ($0 * 31 + Int($1.value)) % 10000 }
        return BankHomeSummary(
            isOpen: detail != nil, currency: e.homeCurrency, holder: name,
            lastFour: String(format: "%04d", digits),
            balance: detail?.balance ?? 0, available: detail?.available ?? 0,
            overdraftLimit: detail?.overdraftLimit ?? 0, overdraftUsed: detail?.overdraftUsed ?? 0,
            monthChange: detail?.monthChange, chart: values, chartLabels: labels, chartRange: (lo - pad)...(hi + pad),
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
