import Foundation
import GameCore
import Simulation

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
    var loop: DayLoopResult?
    var claim: DayClaim
    var report: DayReport
}

enum DayCompute {
    private static func lifetimeRevenue(_ e: GameEngine) -> Double {
        e.state.companies.reduce(0) { (sum: Double, co: Company) -> Double in sum + (co.activity.total["rev"] ?? 0) }
    }

    static func run(_ start: GameEngine, paysDrops: Bool) -> DayResult {
        let span = Perf.begin(.dayCompute)
        defer { Perf.end(.dayCompute, span) }
        var e = start
        let hadSales: Bool = lifetimeRevenue(start) > 0
        let nwBefore: Double? = e.dayHistory.netWorth.last
        let cashBefore: Double? = e.dayHistory.cash.last
        let debtBefore: Double = e.state.loans.reduce(0) { $0 + $1.balance }
        let cashByEntityBefore: [Int: Double] = e.cashByEntity()
        let tightBefore: Bool = e.cashIsTight
        e.setDropRewardsPaid(paysDrops)
        let out = e.nextDay()
        let celebrations: [Celebration] = e.takeCelebrations()
        let digest: ReportDigest? = e.pendingReportDigest()
        var daily: DailyDigest = e.dailyDigest(fresh: out.newMessages)
        let report: DayReport = e.dayReport(from: start, fresh: out.newMessages)
        let moved = e.cashMoved(since: cashByEntityBefore)
        daily.moneyIn = moved.moneyIn
        daily.moneyOut = moved.moneyOut
        if let nwBefore, let nwAfter = e.dayHistory.netWorth.last, let cashBefore, let cashAfter = e.dayHistory.cash.last {
            daily.netWorthChange = nwAfter - nwBefore
            daily.cashChange = cashAfter - cashBefore
        }
        var firstSale: DayPayment?
        if !out.gameOver, !hadSales, lifetimeRevenue(e) > 0, let sold = e.largestPaymentToday(companyID: nil) {
            var claimed = false
            e.update { s, _, _ in claimed = FirstSale.claim(&s) }
            if claimed { firstSale = DayPayment(amount: sold.amount, from: sold.from) }
        }
        let claim: DayClaim = e.claimDayDrops()
        let payment: DayPayment? = out.gameOver || firstSale != nil ? nil : GameStore.bigPayment(e).map { DayPayment(amount: $0.amount, from: $0.from) }
        return DayResult(engine: e, outcome: out, celebrations: celebrations, digest: digest, daily: daily,
                         turnedTight: !tightBefore && e.cashIsTight, nwBefore: nwBefore, cashBefore: cashBefore,
                         debtBefore: debtBefore, debtAfter: e.state.loans.reduce(0) { $0 + $1.balance }, payment: payment, firstSale: firstSale,
                         loop: e.dayResult, claim: claim, report: report)
    }
}
