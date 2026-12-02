import Foundation
import GameCore
import Simulation

struct DayProfitMark: Sendable, Equatable { var week: Int; var day: Int; var value: Double }
struct DayPayment: Sendable, Equatable { var amount: Double; var from: String }

struct DayResult: Sendable {
    var engine: GameEngine
    var outcome: GameEngine.DayOutcome
    var celebrations: [Celebration]
    var digest: ReportDigest?
    var daily: DailyDigest
    var turnedTight: Bool
    var nwBefore: Double?
    var cashBefore: Double?
    var debtBefore: Double
    var debtAfter: Double
    var payment: DayPayment?
    var firstSale: DayPayment?
    var mark: DayProfitMark
}

enum DayCompute {
    static func run(_ start: GameEngine, today: Int, mark: DayProfitMark?) -> DayResult {
        let span = Perf.begin(.dayCompute)
        defer { Perf.end(.dayCompute, span) }
        var e = start
        let nwBefore: Double? = e.dayHistory.netWorth.last
        let cashBefore: Double? = e.dayHistory.cash.last
        let debtBefore: Double = e.state.loans.reduce(0) { $0 + $1.balance }
        let profitBefore: Double = { if let m = mark, m.week == e.state.week, m.day == e.state.day { return m.value }; return e.groupBooksProfit }()
        let tightBefore: Bool = e.cashIsTight
        let out = e.nextDay()
        e.update { s, _, _ in PlayStreak.record(&s, today: today) }
        let celebrations: [Celebration] = e.takeCelebrations()
        let digest: ReportDigest? = e.pendingReportDigest()
        var daily: DailyDigest = e.dailyDigest(fresh: out.newMessages)
        daily.profit = e.groupBooksProfit - profitBefore
        if let nwBefore, let nwAfter = e.dayHistory.netWorth.last, let cashBefore, let cashAfter = e.dayHistory.cash.last {
            daily.netWorthChange = nwAfter - nwBefore
            daily.cashChange = cashAfter - cashBefore
        }
        var firstSale: DayPayment?
        if !out.gameOver, let sold = e.largestPaymentToday(companyID: nil) {
            var claimed = false
            e.update { s, _, _ in claimed = FirstSale.claim(&s) }
            if claimed { firstSale = DayPayment(amount: sold.amount, from: sold.from) }
        }
        let payment: DayPayment? = out.gameOver || firstSale != nil ? nil : GameStore.bigPayment(e).map { DayPayment(amount: $0.amount, from: $0.from) }
        return DayResult(engine: e, outcome: out, celebrations: celebrations, digest: digest, daily: daily,
                         turnedTight: !tightBefore && e.cashIsTight, nwBefore: nwBefore, cashBefore: cashBefore,
                         debtBefore: debtBefore, debtAfter: e.state.loans.reduce(0) { $0 + $1.balance }, payment: payment, firstSale: firstSale,
                         mark: DayProfitMark(week: e.state.week, day: e.state.day, value: e.groupBooksProfit))
    }
}
