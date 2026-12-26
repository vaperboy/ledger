import SwiftUI
import Charts
import Countries

struct AdminHealth: Decodable, Equatable, Sendable {
    struct Day: Decodable, Equatable, Sendable, Identifiable {
        var day: String
        var active: Int
        var new: Int
        var sessions: Int
        var id: String { day }
    }

    struct Week: Decodable, Equatable, Sendable, Identifiable {
        var week: String
        var active: Int
        var id: String { week }
    }

    struct Item: Decodable, Equatable, Sendable, Identifiable {
        var kind: String
        var item: String
        var times: Int
        var gold: Int
        var id: String { kind + ":" + item }
    }

    struct Purchase: Decodable, Equatable, Sendable, Identifiable {
        var product: String
        var times: Int
        var buyers: Int
        var id: String { product }
    }

    struct Economy: Decodable, Equatable, Sendable {
        var money: Double
        var gold: Double
        var places: Int
        var vacant: Int
        var salePrice: Double?
        var sales: Int
        var rentPrice: Double?
        var askPrice: Double?
    }

    struct Stability: Decodable, Equatable, Sendable {
        var build: Int
        var sessions: Int
        var crashes: Int
    }

    var days: [Day]
    var weeks: [Week]
    var items: [Item]
    var purchases: [Purchase]
    var economy: Economy
    var stability: Stability?
}

struct AdminActivity: Decodable, Equatable, Sendable {
    struct Row: Decodable, Equatable, Sendable {
        var group: String
        var title: String
        var value: Int
    }

    var rows: [Row]
}

enum AdminHealthSummary {
    static func activity(_ a: AdminActivity) -> [AdminUsageGroup] {
        var order: [String] = []
        var found: [String: [AdminUsageLine]] = [:]
        for r in a.rows {
            if found[r.group] == nil { order.append(r.group) }
            found[r.group, default: []].append(AdminUsageLine(title: r.title, value: "\(r.value)"))
        }
        return order.map { (g: String) -> AdminUsageGroup in AdminUsageGroup(title: g, lines: found[g] ?? []) }
    }

    static func figure(_ v: Double?) -> String {
        v.map { (n: Double) -> String in NumberStyle.home.number(n, decimals: 0) } ?? "\u{2013}"
    }

    static func economy(_ e: AdminHealth.Economy) -> [AdminUsageLine] {
        let share: String = e.places > 0 ? Figures.percent(Double(e.vacant) / Double(e.places), decimals: 0) : "\u{2013}"
        return [
            AdminUsageLine(title: "Money held by players", value: figure(e.money), detail: "in kroner"),
            AdminUsageLine(title: "Gold held by players", value: figure(e.gold)),
            AdminUsageLine(title: "Vacant places", value: "\(e.vacant)", detail: "\(share) of \(e.places)"),
            AdminUsageLine(title: "Average sale price", value: figure(e.salePrice), detail: "\(e.sales) sales"),
            AdminUsageLine(title: "Average rent", value: figure(e.rentPrice)),
            AdminUsageLine(title: "Average asking price", value: figure(e.askPrice)),
        ]
    }

    static func spending(_ h: AdminHealth) -> [AdminUsageLine] {
        h.items.map { (i: AdminHealth.Item) -> AdminUsageLine in
            AdminUsageLine(title: i.item.isEmpty ? i.kind : i.kind + ": " + i.item, value: "\(i.gold) gold", detail: "\(i.times) times")
        }
    }

    static func purchases(_ h: AdminHealth) -> [AdminUsageLine] {
        h.purchases.map { (p: AdminHealth.Purchase) -> AdminUsageLine in
            AdminUsageLine(title: p.product, value: "\(p.times)", detail: "\(p.buyers) buyers")
        }
    }

    static func stopped(_ funnel: AdminFunnel) -> [AdminUsageLine] {
        let titles: [String: String] = Dictionary(uniqueKeysWithValues: AdminUsageSummary.steps.map { ($0.id, $0.title) })
        let top: [AdminFunnel.Step] = Array(funnel.quitPoints.sorted { (a: AdminFunnel.Step, b: AdminFunnel.Step) -> Bool in a.players > b.players }.prefix(5))
        return top.map { (s: AdminFunnel.Step) -> AdminUsageLine in
            AdminUsageLine(title: titles[s.step] ?? s.step, value: "\(s.players)")
        }
    }

    static func crashesPerHundred(_ s: AdminHealth.Stability) -> String {
        s.sessions > 0 ? NumberStyle.home.number(Double(s.crashes) * 100 / Double(s.sessions), decimals: 1) : "\u{2013}"
    }
}

struct AdminHealthSection: View {
    let model: AdminModel
    @Environment(\.mbAccent) private var accent

    var body: some View {
        if let h = model.health {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                daily(h)
                weekly(h)
                if let report = model.usage {
                    lines("Coming back", AdminUsageSummary.returning(report.retention))
                    lines("Where new players stop", AdminHealthSummary.stopped(report.funnel))
                }
                lines("Economy", AdminHealthSummary.economy(h.economy))
                if let a = model.activity {
                    ForEach(AdminHealthSummary.activity(a)) { (g: AdminUsageGroup) in lines(g.title + ", last 30 days", g.lines) }
                }
                lines("Gold spent, last 30 days", AdminHealthSummary.spending(h))
                lines("Paid purchases, last 30 days", AdminHealthSummary.purchases(h))
                if let s = h.stability {
                    lines("Build \(s.build)", [AdminUsageLine(title: "Crash reports per 100 sessions", value: AdminHealthSummary.crashesPerHundred(s),
                                                               detail: "\(s.crashes) crash reports, \(s.sessions) sessions")])
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("admin-health")
        }
    }

    private func daily(_ h: AdminHealth) -> some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                AdminHeading(title: "Players each day", note: "Today: \(h.days.last?.active ?? 0) active, \(h.days.last?.new ?? 0) new, \(h.days.last?.sessions ?? 0) sessions")
                Chart {
                    ForEach(h.days) { (d: AdminHealth.Day) in
                        LineMark(x: .value("Day", d.day), y: .value("Players", d.active), series: .value("Line", "Active"))
                            .foregroundStyle(accent.color)
                        LineMark(x: .value("Day", d.day), y: .value("Players", d.new), series: .value("Line", "New"))
                            .foregroundStyle(MB.inkSoft)
                    }
                }
                .chartXAxis(.hidden)
                .frame(height: 120)
                .accessibilityLabel("Active and new players each day")
            }
        }
    }

    private func weekly(_ h: AdminHealth) -> some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                AdminHeading(title: "Players each week", note: "This week: \(h.weeks.last?.active ?? 0)")
                Chart(h.weeks) { (w: AdminHealth.Week) in
                    BarMark(x: .value("Week", w.week), y: .value("Players", w.active))
                        .foregroundStyle(accent.color)
                }
                .chartXAxis(.hidden)
                .frame(height: 120)
                .accessibilityLabel("Active players each week")
            }
        }
    }

    private func lines(_ title: String, _ rows: [AdminUsageLine]) -> some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                AdminHeading(title: title)
                if rows.isEmpty { Text("Nothing yet.").mbText(.caption, color: MB.inkSoft) }
                ForEach(rows) { (l: AdminUsageLine) in
                    AdminRow(title: l.title, detail: l.detail, value: l.value)
                        .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
