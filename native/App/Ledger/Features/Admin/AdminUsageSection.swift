import SwiftUI
import Countries

struct AdminUsage: Decodable, Equatable, Sendable {
    struct Row: Decodable, Equatable, Sendable {
        var week: String
        var metric: String
        var key: String
        var value: Double
    }

    var rows: [Row]
}

struct AdminRetention: Decodable, Equatable, Sendable {
    struct Cohort: Decodable, Equatable, Sendable {
        var day: String
        var size: Int
        var d1: Int?
        var d7: Int?
        var d30: Int?
    }

    var cohorts: [Cohort]
}

struct AdminFunnel: Decodable, Equatable, Sendable {
    struct Step: Decodable, Equatable, Sendable {
        var step: String
        var players: Int
    }

    var steps: [Step]
    var quitPoints: [Step]
}

struct AdminUsageReport: Equatable, Sendable {
    var usage: AdminUsage
    var retention: AdminRetention
    var funnel: AdminFunnel
}

struct AdminUsageLine: Equatable, Identifiable, Sendable {
    var title: String
    var value: String
    var detail: String = ""
    var id: String { title }
}

struct AdminUsageGroup: Equatable, Identifiable, Sendable {
    var title: String
    var lines: [AdminUsageLine]
    var id: String { title }
}

enum AdminUsageSummary {
    static let steps: [(id: String, title: String)] = [
        ("funnel_start", "Opened the game"), ("funnel_face", "Chose a face"), ("funnel_name", "Chose a name"), ("funnel_country", "Chose a country"),
        ("tutorial_chooseTrade", "Tutorial: choose a trade"), ("tutorial_setUpCompany", "Tutorial: set up the company"), ("tutorial_signCompany", "Tutorial: sign the company"),
        ("funnel_company", "Started a company"), ("tutorial_setPrice", "Tutorial: set a price"), ("tutorial_hire", "Tutorial: hire"), ("tutorial_equipment", "Tutorial: equipment"),
        ("tutorial_suppliers", "Tutorial: suppliers"), ("tutorial_nextDay", "Tutorial: press Next day"), ("tutorial_readResult", "Tutorial: read the result"), ("tutorial_done", "Finished the tutorial"),
        ("funnel_next_day", "Pressed Next day"), ("funnel_first_sale", "Made a first sale"),
    ]

    static let metrics: [(group: String, rows: [(metric: String, title: String)])] = [
        ("Homes", [("players_with_homes", "Players with a home"), ("homes_owned", "Homes owned"), ("players_letting", "Players letting a home"),
                   ("home_sharers", "Players showing homes"), ("home_listed", "Homes listed for sale"), ("home_sold", "Homes sold"),
                   ("home_likes", "Room likes"), ("home_notes", "Guest book notes")]),
        ("Company sales", [("company_listed", "Companies listed"), ("company_bids", "Bids"), ("company_sold", "Sales"),
                           ("private_offers", "Private offers"), ("private_offers_done", "Private offers accepted")]),
        ("Map", [("players_with_places", "Players with a place"), ("places_owned", "Buildings owned"), ("city_taken", "Town places taken first"),
                 ("places_held", "Town places held")]),
        ("Marketing", [("players_with_agency", "Players with an agency"), ("agency_campaigns", "Agency campaigns")]),
        ("Season and missions", [("pass_owners", "Battle Pass owners, new"), ("pass_players", "Players claiming pass rewards"), ("pass_claims", "Pass rewards claimed"),
                                 ("mission_players", "Players claiming missions"), ("mission_claims", "Mission rewards claimed")]),
        ("Store", [("store_set", "Purchases by set"), ("store_set_gold", "Gold by set"), ("store_money", "Paid purchases")]),
        ("Notifications", [("push_sent", "Sent by the server"), ("push_local", "Shown by the phone"), ("push_open", "Opened")]),
    ]

    static func returning(_ retention: AdminRetention) -> [AdminUsageLine] {
        let days: [(String, KeyPath<AdminRetention.Cohort, Int?>)] = [("Back after 1 day", \.d1), ("Back after 7 days", \.d7), ("Back after 30 days", \.d30)]
        return days.map { (entry: (String, KeyPath<AdminRetention.Cohort, Int?>)) -> AdminUsageLine in
            let (title, path) = entry
            let due: [AdminRetention.Cohort] = retention.cohorts.filter { (c: AdminRetention.Cohort) -> Bool in c[keyPath: path] != nil }
            let size: Int = due.reduce(0) { $0 + $1.size }
            let back: Int = due.reduce(0) { $0 + ($1[keyPath: path] ?? 0) }
            return AdminUsageLine(title: title, value: size > 0 ? Figures.percent(Double(back) / Double(size), decimals: 0) : "\u{2013}",
                                  detail: "\(back) of \(size) new players")
        }
    }

    static func firstSession(_ funnel: AdminFunnel) -> [AdminUsageLine] {
        let count: [String: Int] = Dictionary(funnel.steps.map { ($0.step, $0.players) }, uniquingKeysWith: +)
        let quit: [String: Int] = Dictionary(funnel.quitPoints.map { ($0.step, $0.players) }, uniquingKeysWith: +)
        return steps.map { (step: (id: String, title: String)) -> AdminUsageLine in
            AdminUsageLine(title: step.title, value: "\(count[step.id] ?? 0)", detail: quit[step.id].map { (n: Int) -> String in "\(n) stopped here" } ?? "")
        }
    }

    static func features(_ usage: AdminUsage) -> [AdminUsageGroup] {
        let weeks: [String] = Array(Set(usage.rows.map(\.week))).sorted()
        let now: String = weeks.last ?? ""
        let before: String = weeks.dropLast().last ?? ""
        return metrics.map { (entry: (group: String, rows: [(metric: String, title: String)])) -> AdminUsageGroup in
            var lines: [AdminUsageLine] = []
            for row in entry.rows {
                let found: [AdminUsage.Row] = usage.rows.filter { (r: AdminUsage.Row) -> Bool in r.metric == row.metric }
                let keys: [String] = Array(Set(found.filter { $0.week == now || $0.week == before }.map(\.key))).sorted()
                for key in keys.isEmpty ? [""] : keys {
                    func sum(_ week: String) -> Int { Int(found.filter { $0.week == week && $0.key == key }.reduce(0) { $0 + $1.value }.rounded()) }
                    let title: String = key.isEmpty ? row.title : row.title + ": " + key
                    lines.append(AdminUsageLine(title: title, value: "\(sum(now))", detail: before.isEmpty ? "" : "\(sum(before)) the week before"))
                }
            }
            return AdminUsageGroup(title: entry.group, lines: lines)
        }
    }
}

struct AdminUsageSection: View {
    let model: AdminModel

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let report = model.usage {
                card("Coming back", "New players of the last 60 days", AdminUsageSummary.returning(report.retention))
                card("First session", "Players of the last 30 days", AdminUsageSummary.firstSession(report.funnel))
                ForEach(AdminUsageSummary.features(report.usage)) { (g: AdminUsageGroup) in
                    card(g.title, "This week so far", g.lines)
                }
            } else {
                AdminCard { Text("Usage numbers are not on the server yet.").mbText(.body, color: MB.inkSoft) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("admin-usage")
    }

    private func card(_ title: String, _ note: String, _ lines: [AdminUsageLine]) -> some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                AdminHeading(title: title, note: note)
                ForEach(lines) { (l: AdminUsageLine) in
                    AdminRow(title: l.title, detail: l.detail, value: l.value)
                        .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
