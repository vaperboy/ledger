import Foundation
import GameCore
import Countries

public struct WeekStoryInput: Equatable, Sendable {
    public var noun: String
    public var cashBelowZeroCompany: String?
    public var badEventHeadline: String?
    public var badEventCostShare: Double
    public var profit: Double
    public var lastWeekProfit: Double?
    public var profitableRunBefore: Int
    public var hadProfitBefore: Bool
    public var completedGoalPastTense: String?
    public var bestOfLast12: Bool
    public var worstOfLast12: Bool
    public var topSellerChange: String?
    public var briefing: String
    public var drivenBy: String?

    public init(noun: String = "week", cashBelowZeroCompany: String? = nil, badEventHeadline: String? = nil, badEventCostShare: Double = 0,
                profit: Double = 0, lastWeekProfit: Double? = nil, profitableRunBefore: Int = 0, hadProfitBefore: Bool = false,
                completedGoalPastTense: String? = nil, bestOfLast12: Bool = false, worstOfLast12: Bool = false,
                topSellerChange: String? = nil, briefing: String = "", drivenBy: String? = nil) {
        self.noun = noun; self.cashBelowZeroCompany = cashBelowZeroCompany
        self.badEventHeadline = badEventHeadline; self.badEventCostShare = badEventCostShare
        self.profit = profit; self.lastWeekProfit = lastWeekProfit
        self.profitableRunBefore = profitableRunBefore; self.hadProfitBefore = hadProfitBefore
        self.completedGoalPastTense = completedGoalPastTense
        self.bestOfLast12 = bestOfLast12; self.worstOfLast12 = worstOfLast12
        self.topSellerChange = topSellerChange; self.briefing = briefing; self.drivenBy = drivenBy
    }
}

public enum WeekStory {
    public static let maxLength = 110

    public static func sentence(_ i: WeekStoryInput) -> String {
        cap(pick(i))
    }

    private static func pick(_ i: WeekStoryInput) -> String {
        if let c = i.cashBelowZeroCompany { return "\(c) ran out of cash. A bill waits for next week." }
        if let h = i.badEventHeadline, i.badEventCostShare > 0.10 { return oneSentence(h) }
        if let flip = flipSentence(i) { return named(flip, i) }
        if let g = i.completedGoalPastTense, !g.isEmpty { return g }
        if i.bestOfLast12 { return named(i.noun == "week" ? "Your best week yet." : "Your best \(i.noun) yet.", i) }
        if i.worstOfLast12 { return named(worstText(i.noun), i) }
        if let s = i.topSellerChange { return "\(s) is now your best seller." }
        return named(i.briefing, i)
    }

    private static func flipSentence(_ i: WeekStoryInput) -> String? {
        guard let last = i.lastWeekProfit else { return nil }
        if i.profit > 0 && last <= 0 { return i.hadProfitBefore ? "Back in profit." : "First profitable \(i.noun)." }
        if i.profit < 0 && last > 0 {
            let n: Int = i.profitableRunBefore + 1
            return "First loss in \(n) \(i.noun)\(n == 1 ? "" : "s")."
        }
        return nil
    }

    private static func worstText(_ noun: String) -> String {
        switch noun {
        case "week": return "Slowest week in three months."
        case "month": return "Weakest month in a year."
        default: return "Weakest year so far."
        }
    }

    private static func named(_ text: String, _ i: WeekStoryInput) -> String {
        guard let who = i.drivenBy, !who.isEmpty, !text.isEmpty else { return text }
        let both: String = text + " " + who + " drove it."
        return both.count <= maxLength ? both : text
    }

    static func oneSentence(_ text: String) -> String {
        let t: String = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var end: String.Index = t.endIndex
        for (idx, ch) in zip(t.indices, t) where ch == "." || ch == "!" || ch == "?" {
            end = idx
            break
        }
        var first: String = String(t[t.startIndex..<end]).trimmingCharacters(in: .whitespaces)
        if first.isEmpty { first = t }
        if let last = first.last, last != "." && last != "!" && last != "?" { first += "." }
        return first
    }

    private static func cap(_ s: String) -> String {
        if s.count <= maxLength { return s }
        return String(s.prefix(maxLength - 1)) + "…"
    }
}

public struct WeekNextStep: Equatable, Sendable {
    public var title: String
    public var detail: String
    public var buttonTitle: String
    public var action: Suggestion.Action
    public var expiresInWeeks: Int?
}

public struct WeekMover: Equatable, Sendable {
    public var label: String
    public var change: Double
    public var isCost: Bool
}

public struct WeekExtreme: Equatable, Sendable {
    public var heading: String
    public var title: String
    public var profit: Double
}

public struct WeekRecap: Equatable, Sendable {
    public var kind: ReportKind
    public var sales: Double
    public var costs: Double
    public var profit: Double
    public var previousProfit: Double?
    public var story: String
    public var record: String?
    public var next: WeekNextStep?
    public var companyCount: Int
    public var movers: [WeekMover] = []
    public var extremes: String? = nil
    public var extremeItems: [WeekExtreme] = []
    public var monthStrip: [Double] = []
    public var taxPaid: Double = 0
    public var netWorthChange: Double = 0

    public var delta: Double? { previousProfit.map { profit - $0 } }
}

public extension GameEngine {
    func weekStoryInput(for r: PeriodReport) -> WeekStoryInput {
        let cur = homeCurrency
        func amount(_ v: Double) -> String { cur.amount(abs(v)) }
        let g = r.group
        let profit: Double = g.pnl.netProfit
        let hist: [PeriodReport] = Array(reports(r.kind).filter { $0.id < r.id }.suffix(12))
        let profits: [Double] = hist.map { $0.group.pnl.netProfit }
        var run = 0
        for p in profits.reversed() { if p > 0 { run += 1 } else { break } }

        var input = WeekStoryInput(noun: r.kind.noun)
        input.profit = profit
        input.lastWeekProfit = r.previous?.pnl.netProfit
        input.profitableRunBefore = run
        input.hadProfitBefore = profits.contains { $0 > 0 }
        input.completedGoalPastTense = PlayerGoals.ladderPastTense(state, firstWeek: r.firstWeek, lastWeek: r.lastWeek)
        input.cashBelowZeroCompany = g.accountEnd < 0 ? "Your account" : nil
        if let bad = g.events.first(where: { $0.tone == "bad" }) {
            let hit: Double = g.pnl.fines + g.pnl.losses
            input.badEventHeadline = bad.text
            input.badEventCostShare = g.pnl.revenue > 0 ? hit / g.pnl.revenue : (hit > 0 ? 1 : 0)
        }
        if profits.count >= 2, profit > 0, let top = profits.max(), profit > top { input.bestOfLast12 = true }
        if profits.count >= 6, let low = profits.min(), profit < low { input.worstOfLast12 = true }
        if r.companies.count > 1 {
            let top = r.companies.max { $0.pnl.revenue < $1.pnl.revenue }
            let before = r.previous?.companies.max { $0.pnl.revenue < $1.pnl.revenue }
            if let top, top.pnl.revenue > 0, let before, before.pnl.revenue > 0, before.id != top.id { input.topSellerChange = top.name }
            input.drivenBy = driver(of: r)
        }
        let lead: String = profit >= 0 ? "A profit of \(amount(profit))" : "A loss of \(amount(profit))"
        input.briefing = g.pnl.revenue > 0.5 ? lead + " on \(amount(g.pnl.revenue)) of sales." : lead + "."
        return input
    }

    private func driver(of r: PeriodReport) -> String? {
        if let prev = r.previous {
            var bestMove: (name: String, move: Double)?
            for c in r.companies {
                let before: Double = prev.companies.first { $0.id == c.id }?.pnl.netProfit ?? 0
                let move: Double = c.pnl.netProfit - before
                if bestMove == nil || abs(move) > abs(bestMove!.move) { bestMove = (c.name, move) }
            }
            return bestMove?.name
        }
        return (r.group.pnl.netProfit >= 0 ? r.best : r.worst)?.name
    }

    func weekRecap(kind: ReportKind, id: Int) -> WeekRecap? {
        guard let r = reports(kind).first(where: { $0.id == id }) else { return nil }
        let g = r.group
        let profit: Double = g.pnl.netProfit
        let sales: Double = g.pnl.revenue
        var recap = WeekRecap(kind: kind, sales: sales, costs: max(0, sales - profit), profit: profit, previousProfit: r.previous?.pnl.netProfit,
                              story: WeekStory.sentence(weekStoryInput(for: r)), record: nil, next: weekNextStep(), companyCount: r.companies.count)
        recap.record = recordLine(for: r)
        recap.taxPaid = g.taxPaid
        recap.netWorthChange = r.netWorthChange
        if kind != .week {
            recap.movers = movers(of: r)
            recap.extremes = extremesLine(for: r)
            recap.extremeItems = extremeItems(for: r)
        }
        if kind == .year { recap.monthStrip = monthProfits(in: r) }
        return recap
    }

    private func movers(of r: PeriodReport) -> [WeekMover] {
        guard let prev = r.previous else { return [] }
        var income: [WeekMover] = []
        if r.companies.count > 1 {
            for c in r.companies {
                let before: Double = prev.companies.first { $0.id == c.id }?.pnl.revenue ?? 0
                income.append(WeekMover(label: c.name + " sales", change: c.pnl.revenue - before, isCost: false))
            }
        } else {
            income.append(WeekMover(label: "Sales", change: r.group.pnl.revenue - prev.pnl.revenue, isCost: false))
        }
        var costs: [WeekMover] = []
        let before: [ReportPnL.Line] = prev.pnl.costLines
        for (n, line) in r.group.pnl.costLines.enumerated() where n < before.count {
            costs.append(WeekMover(label: line.label, change: line.amount - before[n].amount, isCost: true))
        }
        let inTop: [WeekMover] = income.filter { abs($0.change) >= 0.5 }.sorted { abs($0.change) > abs($1.change) }
        let coTop: [WeekMover] = costs.filter { abs($0.change) >= 0.5 }.sorted { abs($0.change) > abs($1.change) }
        return Array(inTop.prefix(2)) + Array(coTop.prefix(2))
    }

    private func signedAmount(_ v: Double) -> String {
        let t: String = homeCurrency.amount(abs(v))
        return (v < 0 ? "-" : "+") + t
    }

    private func extremesLine(for r: PeriodReport) -> String? {
        if r.kind == .month {
            let weeks: [PeriodReport] = reports(.week).filter { $0.id >= r.firstWeek && $0.id <= r.lastWeek }
            guard weeks.count >= 2, let best = weeks.max(by: { $0.group.pnl.netProfit < $1.group.pnl.netProfit }),
                  let low = weeks.min(by: { $0.group.pnl.netProfit < $1.group.pnl.netProfit }), best.id != low.id else { return nil }
            return "Best: \(best.title) \(signedAmount(best.group.pnl.netProfit)). Slowest: \(low.title) \(signedAmount(low.group.pnl.netProfit))."
        }
        let months: [PeriodReport] = reports(.month).filter { $0.id >= r.firstWeek && $0.id <= r.lastWeek }
        guard let best = months.max(by: { $0.group.pnl.netProfit < $1.group.pnl.netProfit }) else { return nil }
        return "Best month: \(best.title) \(signedAmount(best.group.pnl.netProfit))."
    }

    private func extremeItems(for r: PeriodReport) -> [WeekExtreme] {
        if r.kind == .month {
            let weeks: [PeriodReport] = reports(.week).filter { $0.id >= r.firstWeek && $0.id <= r.lastWeek }
            guard weeks.count >= 2, let best = weeks.max(by: { $0.group.pnl.netProfit < $1.group.pnl.netProfit }),
                  let low = weeks.min(by: { $0.group.pnl.netProfit < $1.group.pnl.netProfit }), best.id != low.id else { return [] }
            return [WeekExtreme(heading: "Best", title: best.title, profit: best.group.pnl.netProfit),
                    WeekExtreme(heading: "Slowest", title: low.title, profit: low.group.pnl.netProfit)]
        }
        let months: [PeriodReport] = reports(.month).filter { $0.id >= r.firstWeek && $0.id <= r.lastWeek }
        guard let best = months.max(by: { $0.group.pnl.netProfit < $1.group.pnl.netProfit }) else { return [] }
        return [WeekExtreme(heading: "Best month", title: best.title, profit: best.group.pnl.netProfit)]
    }

    private func monthProfits(in r: PeriodReport) -> [Double] {
        let months: [PeriodReport] = reports(.month).filter { $0.id >= r.firstWeek && $0.id <= r.lastWeek }
        return Array(months.suffix(12).map { $0.group.pnl.netProfit })
    }

    private func recordLine(for r: PeriodReport) -> String? {
        let profit: Double = r.group.pnl.netProfit
        let earlier: [Double] = reports(r.kind).filter { $0.id < r.id }.suffix(52).map { $0.group.pnl.netProfit }
        if earlier.count >= 2, profit > 0, let top = earlier.max(), profit > top { return "Best \(r.kind.noun) so far" }
        let million: Double = homeCurrency.scaledPrice(1_000_000)
        if r.netWorthStart.total < million && r.netWorthEnd.total >= million {
            return "Net worth passed " + homeCurrency.amount(million)
        }
        return nil
    }

    func weekNextStep() -> WeekNextStep? {
        let open: [Message] = openDecisions
        if let m = open.first(where: { $0.isAlert }) { return step(for: m) }
        let withExpiry: [Message] = open.filter { $0.expiresWeek != nil }.sorted { ($0.expiresWeek ?? 0) < ($1.expiresWeek ?? 0) }
        if let m = withExpiry.first { return step(for: m) }
        if let s = suggestions(limit: 8).first(where: { $0.tone != .neutral }) {
            return WeekNextStep(title: s.title, detail: s.detail, buttonTitle: s.actionLabel, action: s.action, expiresInWeeks: nil)
        }
        return nil
    }

    private func step(for m: Message) -> WeekNextStep {
        var left: Int?
        var detail: String = WeekStory.oneSentence(m.body)
        if let e = m.expiresWeek {
            let n: Int = max(0, e - state.week)
            left = n
            detail = n == 0 ? "Closes this week." : "Closes in \(n) week\(n == 1 ? "" : "s")."
        }
        return WeekNextStep(title: m.title, detail: detail, buttonTitle: "Open Inbox", action: .openMessage(m.id), expiresInWeeks: left)
    }
}

public extension GameEngine {
    func cashByEntity() -> [Int: Double] {
        var out: [Int: Double] = [-1: state.cash]
        for co in state.companies { out[co.id] = state.cash }
        return out
    }

    func cashMoved(since before: [Int: Double]) -> (moneyIn: Double, moneyOut: Double) {
        var inflow = 0.0, outflow = 0.0
        for (id, now) in cashByEntity() {
            let delta = now - (before[id] ?? now)
            if delta > 0 { inflow += delta } else { outflow -= delta }
        }
        return (inflow, outflow)
    }
}
