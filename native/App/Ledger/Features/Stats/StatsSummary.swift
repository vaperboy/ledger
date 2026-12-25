import Foundation
import GameCore
import Businesses
import Simulation

struct InsightsSummary: Equatable, Sendable {
    struct Move: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var amount: Double
    }

    var series365: [Double]
    var moves: [Move]
    var cash: [Double]
    var runwayDays: Int?
    var change365: Double

    static func make(_ e: GameEngine) -> InsightsSummary {
        let series: [Double] = e.netWorthSeries(days: 365)
        let hist: DayHistory = e.dayHistory
        var out: [Move] = []
        for c in e.state.companies where c.status.isLive {
            guard let s = hist.perCompany[c.id], let ch = DayHistory.change(s, days: 30) else { continue }
            out.append(Move(id: c.id, name: c.name, amount: ch.amount))
        }
        out.sort { (a: Move, b: Move) -> Bool in a.amount > b.amount }
        let cash: [Double] = Array(hist.cash.suffix(30))
        return InsightsSummary(series365: series, moves: Array(out.prefix(6)), cash: cash, runwayDays: runway(cash),
                               change365: (series.last ?? 0) - (series.first ?? 0))
    }

    static func runway(_ cash: [Double]) -> Int? {
        guard cash.count >= 2, let first = cash.first, let last = cash.last, last > 0, first > last else { return nil }
        let burn: Double = (first - last) / Double(cash.count - 1)
        return Int(last / burn)
    }
}

struct StatsSummary: Equatable, Sendable, ScreenSummary {
    struct Week: Equatable, Sendable, Identifiable {
        var id: Int
        var profit: Double
    }

    struct Total: Equatable, Sendable, Identifiable {
        var label: String
        var amount: Double
        var id: String { label }
    }

    struct Records: Equatable, Sendable {
        var bestDay: Double
        var bestWeek: Double
        var biggestSale: Double
        var companiesSold: Int
        var isEmpty: Bool { bestDay <= 0 && bestWeek <= 0 && biggestSale <= 0 && companiesSold <= 0 }
    }

    var days: Int
    var companies: [CompanyCardSummary]
    var weeks: [Week]
    var beforeTax: Double
    var worstWeek: Week?
    var totals: [Total]
    var records: Records
    var reviewOpen: Bool
    var insights: InsightsSummary

    @MainActor
    static func make(_ e: GameEngine) -> StatsSummary {
        let s: GameState = e.state
        let m: MilestoneProgress = e.milestoneProgress
        let closed: [PeriodReport] = Array(e.reports(.week).suffix(HomeProfitRange.week.shown - 1))
        let points: [Double] = e.profitHistory(.week, count: HomeProfitRange.week.shown)
        let ids: [Int] = closed.map(\.id) + [(closed.last?.id ?? s.week) + 1]
        let weeks: [Week] = zip(ids, points).map { (id: Int, profit: Double) -> Week in Week(id: id, profit: profit) }
        let worth: [Double] = e.dayHistory.netWorth
        var bestDay: Double = 0
        for i in worth.indices.dropFirst() { bestDay = max(bestDay, worth[i] - worth[i - 1]) }
        let biggestSale: Double = s.statement.filter { (l: StatementLine) -> Bool in l.label.hasPrefix("Sold ") || l.label.contains("sale of") }
            .map { (l: StatementLine) -> Double in l.amount }.max() ?? 0
        var totals: [Total] = []
        if s.stats.taxPaid > 0 { totals.append(Total(label: "Tax paid in all", amount: s.stats.taxPaid)) }
        if s.stats.wagesPaid > 0 { totals.append(Total(label: "Wages paid in all", amount: s.stats.wagesPaid)) }
        if s.stats.dividendsReceived > 0 { totals.append(Total(label: "Dividends you received", amount: s.stats.dividendsReceived)) }
        let live: [Company] = s.companies.filter { (c: Company) -> Bool in c.status.isLive }
        return StatsSummary(
            days: s.week * 7 + s.day,
            companies: live.map { (c: Company) -> CompanyCardSummary in HomeSummary.makeCompany(c, e, cards: []) },
            weeks: weeks, beforeTax: e.profitNow(.week).beforeTax, worstWeek: weeks.dropLast().min { (a: Week, b: Week) -> Bool in a.profit < b.profit }, totals: totals,
            records: Records(bestDay: bestDay, bestWeek: m.bestWeek, biggestSale: biggestSale, companiesSold: s.stats.companiesSold),
            reviewOpen: Gates.reviewOpen(s), insights: InsightsSummary.make(e))
    }
}
