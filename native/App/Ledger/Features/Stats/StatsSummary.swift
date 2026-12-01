import Foundation
import GameCore
import Businesses
import Simulation

typealias NetWorthCardRange = MBGlowChart.Range

struct NetWorthSummary: Equatable, Sendable {
    var card: MBBankCardSummary
    var total: Double
    var currencyCode: String
    var series: [NetWorthCardRange: [Double]]
    var change: [NetWorthCardRange: Double]
    var labels: [NetWorthCardRange: [String]]
    var valueLabels: [NetWorthCardRange: [String]]
    var spoken: [NetWorthCardRange: String]

    static func make(_ e: GameEngine) -> NetWorthSummary {
        let cur = e.homeCurrency
        let total: Double = e.netWorth.total
        let days: [NetWorthCardRange: Int] = [.week: 7, .month: 30, .year: 365]
        var series: [NetWorthCardRange: [Double]] = [:]
        var change: [NetWorthCardRange: Double] = [:]
        var labels: [NetWorthCardRange: [String]] = [:]
        var valueLabels: [NetWorthCardRange: [String]] = [:]
        var spoken: [NetWorthCardRange: String] = [:]
        for r in NetWorthCardRange.allCases {
            let s: [Double] = e.netWorthSeries(days: days[r] ?? 30)
            let d: Double = (s.last ?? 0) - (s.first ?? 0)
            let hi: Double = s.max() ?? 0
            let lo: Double = s.min() ?? 0
            series[r] = s
            change[r] = d
            labels[r] = ["", "", "", ""]
            valueLabels[r] = [hi, hi - (hi - lo) / 3, hi - 2 * (hi - lo) / 3, lo].map { (v: Double) -> String in cur.short(v) }
            spoken[r] = "Net worth " + cur.short(s.last ?? 0) + ", " + (d < 0 ? "down " : "up ") + cur.short(abs(d))
        }
        let live: Int = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }.count
        let card = MBBankCardSummary(
            label: "Net worth", amount: total, currency: cur, changeMonth: change[.month], changeWeek: change[.week],
            numberLine: "\(live) COMPANIES  ••••  LEVEL \(e.playerLevel.level)", holder: "", holderCaption: "HOLDER",
            expCaption: "EXP", expText: "--/--", spoken: spoken[.month] ?? "")
        return NetWorthSummary(card: card, total: total, currencyCode: cur.country.currencyCode, series: series, change: change,
                               labels: labels, valueLabels: valueLabels, spoken: spoken)
    }
}

struct CompanyCardSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var name: String
    var kindLine: String
    var picture: MBArtKey?
    var crest: MBArtKey?
    var status: MBStatusPill.State
    var statusText: String
    var weekProfit: Double
    var currencyCode: String
    var spark: [Double]

    static func make(_ e: GameEngine, _ co: Company) -> CompanyCardSummary {
        let h: CompanyHealth = e.companyHealth(co)
        let logo: String = e.companyLogoID(companyID: co.id)
        var status: MBStatusPill.State = .ok
        var text: String = h.label
        if co.status == .closed {
            status = .closed
            text = "Closed"
        } else if co.cash < 0 {
            status = .bad
            text = "Out of cash"
        } else if h.label == "Struggling" {
            status = .bad
        } else if h.label == "Tight" {
            status = .tight
        }
        return CompanyCardSummary(
            id: co.id, name: co.name, kindLine: e.tradeName(co) + " · " + e.cityName(co),
            picture: .file("trade." + co.type), crest: logo.isEmpty ? nil : .cell(sheet: "logos", cell: logo),
            status: status, statusText: text, weekProfit: Books.profit(co.books.week),
            currencyCode: e.currency(for: co).country.currencyCode,
            spark: Array((e.dayHistory.perCompany[co.id] ?? []).suffix(14)))
    }
}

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
    struct Week: Equatable, Sendable {
        var sales: Double
        var costs: Double
        var profit: Double
        var title: String
    }

    struct Total: Equatable, Sendable, Identifiable {
        var label: String
        var amount: Double
        var id: String { label }
    }

    struct Records: Equatable, Sendable {
        var bestWeek: Double
        var bestStreak: Int
        var companiesSold: Int
        var isEmpty: Bool { bestWeek <= 0 && bestStreak <= 1 && companiesSold <= 0 }
    }

    var netWorth: NetWorthSummary
    var level: Int
    var rank: String
    var levelProgress: Double
    var days: Int
    var companies: [CompanyCardSummary]
    var week: Week?
    var totals: [Total]
    var records: Records
    var reviewOpen: Bool
    var insights: InsightsSummary

    static func make(_ e: GameEngine) -> StatsSummary {
        let s: GameState = e.state
        let info: PlayerLevel.Info = e.playerLevel
        let m: MilestoneProgress = e.milestoneProgress
        var week: Week?
        if let r = e.reports(.week).last {
            let p: ReportPnL = r.group.pnl
            week = Week(sales: p.revenue, costs: p.costs, profit: p.netProfit, title: r.title)
        }
        var totals: [Total] = []
        if s.stats.taxPaid > 0 { totals.append(Total(label: "Tax paid in all", amount: s.stats.taxPaid)) }
        if s.stats.wagesPaid > 0 { totals.append(Total(label: "Wages paid in all", amount: s.stats.wagesPaid)) }
        if s.stats.dividendsReceived > 0 { totals.append(Total(label: "Dividends you received", amount: s.stats.dividendsReceived)) }
        let live: [Company] = s.companies.filter { (c: Company) -> Bool in c.status.isLive }
        return StatsSummary(
            netWorth: NetWorthSummary.make(e), level: info.level, rank: e.careerStatus.rank.title, levelProgress: info.progress,
            days: s.week * 7 + s.day,
            companies: live.map { (c: Company) -> CompanyCardSummary in CompanyCardSummary.make(e, c) },
            week: week, totals: totals,
            records: Records(bestWeek: m.bestWeek, bestStreak: m.bestStreak, companiesSold: s.stats.companiesSold),
            reviewOpen: Gates.reviewOpen(s), insights: InsightsSummary.make(e))
    }
}
