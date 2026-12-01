import Simulation

struct ReportsSummary: ScreenSummary {
    struct LineSummary: Equatable, Sendable, Identifiable {
        var key: ReportLineKey
        var amount: Double
        var previous: Double?
        var id: String { key.id }
    }

    struct MoreLink: Equatable, Sendable, Identifiable {
        var dest: ReportDest
        var title: String
        var subtitle: String?
        var id: String { title }
    }

    struct ReportPageSummary: Equatable, Sendable, Identifiable {
        var id: Int
        var title: String
        var range: String
        var profit: Double
        var previousProfit: Double?
        var netWorth: Double
        var netWorthChange: Double
        var netWorthShare: Double?
        var partial: Bool
        var story: [String]
        var lines: [LineSummary]
        var more: [MoreLink]
    }

    var kind: ReportKind
    var reports: [ReportPageSummary]
    var labels: [String]
    var history: [Double]
    var netWorthHistory: [Double]

    static func make(_ e: GameEngine, kind: ReportKind) -> ReportsSummary {
        let recent = Array(e.reports(kind).suffix(12))
        return ReportsSummary(
            kind: kind,
            reports: recent.map { page($0, kind: kind) },
            labels: recent.map { shortTitle($0) },
            history: recent.map { $0.group.pnl.netProfit },
            netWorthHistory: recent.map { $0.netWorthEnd.total }
        )
    }

    static func shortTitle(_ r: PeriodReport) -> String {
        switch r.kind {
        case .week: return r.title.replacingOccurrences(of: "Week ", with: "W")
        case .month: return String(r.title.prefix(3))
        case .year: return r.title
        }
    }

    private static func page(_ r: PeriodReport, kind: ReportKind) -> ReportPageSummary {
        let before = r.previous?.pnl.costLines ?? []
        let used = r.group.pnl.costLines.filter { line in
            line.amount != 0 || (before.first(where: { $0.id == line.id })?.amount ?? 0) != 0
        }
        var keys: [ReportLineKey] = [.revenue]
        keys += used.map { ReportLineKey.cost($0) }
        keys += [.costs, .beforeTax]
        if r.group.pnl.tax != 0 || (r.previous?.pnl.tax ?? 0) != 0 { keys.append(.tax) }
        keys.append(.net)
        let lines = keys.map { key in
            LineSummary(key: key, amount: key.value(r.group.pnl), previous: r.previous.map { key.value($0.pnl) })
        }

        var more: [MoreLink] = [
            MoreLink(dest: .worth, title: "Net worth", subtitle: "Start, end and what moved it"),
            MoreLink(dest: .cash, title: "Your account", subtitle: "Where the money went"),
            MoreLink(dest: .people, title: "Customers and people", subtitle: nil),
        ]
        if !r.companies.isEmpty {
            more.append(MoreLink(dest: .companies, title: kind == .year ? "Ranking" : "Companies", subtitle: "Net profit and change"))
        }
        if kind == .year {
            more.append(MoreLink(dest: .tax, title: "Tax and dividends", subtitle: nil))
        }
        more.append(MoreLink(dest: .movements, title: ReportPage.movements.rawValue, subtitle: "Every movement of money"))
        more.append(MoreLink(dest: .bills, title: ReportPage.bills.rawValue, subtitle: "What was due and paid"))

        return ReportPageSummary(
            id: r.id, title: r.title, range: r.range,
            profit: r.group.pnl.netProfit, previousProfit: r.previous?.pnl.netProfit,
            netWorth: r.netWorthEnd.total, netWorthChange: r.netWorthChange, netWorthShare: r.netWorthShare,
            partial: r.partial, story: Array(r.summary.prefix(5)), lines: lines, more: more
        )
    }
}
