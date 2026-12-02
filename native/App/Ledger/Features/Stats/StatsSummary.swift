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
        var bestStreak: Int
        var companiesSold: Int
        var isEmpty: Bool { bestDay <= 0 && bestWeek <= 0 && biggestSale <= 0 && bestStreak <= 1 && companiesSold <= 0 }
    }

    var level: Int
    var rank: String
    var levelProgress: Double
    var days: Int
    var companies: [CompanyCardSummary]
    var weeks: [Week]
    var totals: [Total]
    var records: Records
    var reviewOpen: Bool
    var insights: InsightsSummary

    @MainActor
    static func make(_ e: GameEngine) -> StatsSummary {
        let s: GameState = e.state
        let info: PlayerLevel.Info = e.playerLevel
        let m: MilestoneProgress = e.milestoneProgress
        let weeks: [Week] = e.reports(.week).suffix(12).map { (r: PeriodReport) -> Week in Week(id: r.id, profit: r.group.pnl.netProfit) }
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
            level: info.level, rank: e.careerStatus.rank.title, levelProgress: info.progress,
            days: s.week * 7 + s.day,
            companies: live.map { (c: Company) -> CompanyCardSummary in HomeSummary.makeCompany(c, e, cards: []) },
            weeks: weeks, totals: totals,
            records: Records(bestDay: bestDay, bestWeek: m.bestWeek, biggestSale: biggestSale, bestStreak: m.bestStreak, companiesSold: s.stats.companiesSold),
            reviewOpen: Gates.reviewOpen(s), insights: InsightsSummary.make(e))
    }
}
