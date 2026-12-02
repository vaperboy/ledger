import SwiftUI
import Countries
import GameCore
import Simulation

enum ActivityScope: Hashable, Sendable {
    case you
    case company(Int)
}

enum ActivityKind: String, CaseIterable, Hashable, Identifiable, Sendable {
    case income, wages, tax, loans, investments, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .income: return "Income"
        case .wages: return "Wages"
        case .tax: return "Tax"
        case .loans: return "Loans"
        case .investments: return "Investments"
        case .other: return "Bills and costs"
        }
    }
    var why: String {
        switch self {
        case .income: return "Money earned or received"
        case .wages: return "Paid to the people who work for you"
        case .tax: return "Paid to or refunded by the tax office"
        case .loans: return "A loan instalment, interest or overdraft cost"
        case .investments: return "Shares, funds and savings"
        case .other: return "A running cost of the business"
        }
    }

    static func classify(_ label: String, amount: Double) -> ActivityKind {
        let l: String = label.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { l.contains($0) } }
        if has(["tax"]) { return .tax }
        if has(["payroll", "back pay", "wage"]) { return .wages }
        if has(["loan", "overdraft", "interest", "mortgage", "instalment"]) { return .loans }
        if has(["bought", "sold ", "dividend", "fund manager", "savings", "deposit", "showcase funds"]) { return .investments }
        return amount > 0 ? .income : .other
    }
}

struct ActivityRow: Equatable, Sendable, Identifiable {
    var id: String
    var week: Int
    var day: Int?
    var label: String
    var lowerText: String
    var amount: Double
    var amountText: String
    var who: String
    var scope: ActivityScope
    var kind: ActivityKind
    var subtitle: String
    var currencyCode: String
}

struct ActivitySummary: ScreenSummary {
    static let shown = 300

    var rows: [ActivityRow]
    var scopes: [(String, ActivityScope?)]
    var currency: Currency
    var companyCurrencies: [Int: Currency]

    static func == (a: ActivitySummary, b: ActivitySummary) -> Bool {
        a.rows == b.rows
            && a.scopes.map { $0.0 } == b.scopes.map { $0.0 }
            && a.scopes.map { $0.1 } == b.scopes.map { $0.1 }
            && a.currency.country.currencySymbol == b.currency.country.currencySymbol
            && a.currency.rate == b.currency.rate
    }

    func currency(for scope: ActivityScope?) -> Currency {
        if case .company(let id) = scope, let c = companyCurrencies[id] { return c }
        return currency
    }

    static func build(_ e: GameEngine) -> ActivitySummary {
        let home: Currency = e.homeCurrency
        var currencies: [Int: Currency] = [:]
        for co in e.state.companies where co.isOpenOrClosed { currencies[co.id] = e.currency(for: co) }
        func make(id: String, week: Int, day: Int?, label: String, amount: Double, who: String, scope: ActivityScope,
                  balance: Double?, currency: Currency) -> ActivityRow {
            let kind: ActivityKind = ActivityKind.classify(label, amount: amount)
            var sub: String = who + " \u{00B7} " + kind.why
            if let balance { sub += " \u{00B7} balance " + home.short(balance).tidyMoney }
            let sign: String = amount >= 0 ? "+" : "\u{2212}"
            return ActivityRow(id: id, week: week, day: day, label: label.tidyText,
                               lowerText: (label.tidyText + " " + who + " " + kind.title).lowercased(),
                               amount: amount, amountText: sign + currency.short(abs(amount)).tidyMoney, who: who, scope: scope, kind: kind,
                               subtitle: sub, currencyCode: currency.country.currencySymbol)
        }
        var out: [ActivityRow] = []
        for (n, line) in e.state.statement.prefix(shown).enumerated() {
            let place: Company? = line.companyID != 0 ? e.state.company(line.companyID) : nil
            out.append(make(id: "me-\(n)", week: line.week, day: line.day, label: line.label, amount: line.amount,
                            who: place.map { "You, for " + $0.name } ?? "You", scope: .you, balance: line.balanceAfter, currency: home))
        }
        for m in e.companyMovements() {
            out.append(make(id: "co-" + m.id, week: m.week, day: nil, label: m.label, amount: m.amount, who: m.companyName,
                            scope: .company(m.companyID), balance: nil, currency: currencies[m.companyID] ?? home))
        }
        let sorted: [ActivityRow] = out.enumerated().sorted { (a, b) -> Bool in
            if a.element.week != b.element.week { return a.element.week > b.element.week }
            if (a.element.day ?? -1) != (b.element.day ?? -1) { return (a.element.day ?? -1) > (b.element.day ?? -1) }
            return a.offset < b.offset
        }.map { $0.element }
        var scopes: [(String, ActivityScope?)] = [("All accounts", nil), ("You", .you)]
        for co in e.state.companies where co.isOpenOrClosed { scopes.append((co.name, .company(co.id))) }
        return ActivitySummary(rows: sorted, scopes: scopes, currency: home, companyCurrencies: currencies)
    }
}

private struct ActivityFilterKey: Equatable {
    var scope: ActivityScope?
    var kind: ActivityKind?
    var applied: String
    var count: Int
    var revision: Int
}

private struct ActivityDay: Identifiable {
    var id: Int
    var title: String
    var start: Int
    var rows: [ActivityRow]
}

private struct ActivityTotals: Equatable {
    var moneyIn: Double = 0
    var moneyOut: Double = 0
    var lines: Int = 0
}

struct ActivityView: View {
    @Environment(GameStore.self) var store
    @State private var scope: ActivityScope? = nil
    @State private var kind: ActivityKind? = nil
    @State private var query: String = ""
    @State private var applied: String = ""
    @State private var visible: [ActivityRow] = []
    @State private var days: [ActivityDay] = []
    @State private var totals = ActivityTotals()
    @State private var filterKey = 0

    var body: some View {
        let summary: ActivitySummary? = store.summary("activity") { ActivitySummary.build($0) }
        let count: Int = summary?.rows.count ?? 0
        MBScroll {
            if let summary {
                if summary.rows.isEmpty {
                    MBEmptyState(drawing: .emptyActivity, title: "Nothing has moved yet. Sales, wages and tax are listed as they happen.", action: nil)
                        .frame(maxWidth: .infinity, minHeight: 360)
                        .padding(.top, MB.Space.xxl)
                        .accessibilityIdentifier("empty-activity")
                } else {
                    search
                    chips(summary.scopes.map { ($0.0, $0.1) }, selected: scope, identifier: "activity-account") { scope = $0 }
                    chips(kindChips, selected: kind, identifier: "activity-kind") { kind = $0 }
                    totalsCard(summary.currency(for: scope))
                    if visible.isEmpty {
                        MBEmptyState.nothingFound(title: "No movement matches. Clear the search or choose another account or kind.")
                    } else {
                        feed
                    }
                    Text("Your own account keeps the latest \(ActivitySummary.shown) lines; each company keeps its latest \(GameEngine.movementsKept).")
                        .mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .mbScreen(title: "Where the money went", subtitle: "", accent: PhoneApp.stats.mbAccent, showsBack: true)
        .task(id: query) {
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }
            applied = query
        }
        .task(id: ActivityFilterKey(scope: scope, kind: kind, applied: applied, count: count, revision: store.revision)) {
            guard let summary else { return }
            let next: [ActivityRow] = Self.filter(summary.rows, scope: scope, kind: kind, query: applied)
            let nextDays: [ActivityDay] = Self.group(next)
            let nextTotals = ActivityTotals(
                moneyIn: next.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount },
                moneyOut: next.filter { $0.amount < 0 }.reduce(0) { $0 + abs($1.amount) },
                lines: next.count)
            withAnimation(MBMotion.enter) {
                visible = next
                days = nextDays
                totals = nextTotals
                filterKey += 1
            }
        }
    }

    private var search: some View {
        HStack(spacing: MB.Space.s) {
            MBIconView(.magnifier, size: MB.Icon.m, color: MB.inkSoft)
            ZStack(alignment: .leading) {
                MBField(text: $query, prefix: "", suffix: "", message: nil, isAmount: false)
                    .accessibilityIdentifier("activity-search")
                if query.isEmpty {
                    Text("Search what, who or why").mbText(.body, color: MB.inkSoft)
                        .padding(.leading, MB.Space.fieldInset).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        }
    }

    private var kindChips: [(String, ActivityKind?)] {
        var out: [(String, ActivityKind?)] = [("Everything", nil)]
        for k in ActivityKind.allCases { out.append((k.title, k)) }
        return out
    }

    private func chips<T: Hashable>(_ items: [(String, T?)], selected: T?, identifier: String, pick: @escaping (T?) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: MB.Space.s) {
                ForEach(items, id: \.0) { (item: (String, T?)) in
                    MBChip(title: item.0, isSelected: item.1 == selected) { pick(item.1) }
                        .accessibilityIdentifier("\(identifier)-\(item.0)")
                }
            }
        }
    }

    private func totalsCard(_ cur: Currency) -> some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            tile("Came in") { MBRollingFigure(value: totals.moneyIn, currency: cur, role: .cardFigure, kind: .change, feedback: false) }
            tile("Went out") { MBRollingFigure(value: totals.moneyOut, currency: cur, role: .cardFigure, kind: .cost, feedback: false) }
            tile("Lines") {
                Text("\(totals.lines)").mbText(.cardFigure, color: MB.ink)
                    .contentTransition(.numericText(value: Double(totals.lines)))
            }
        }
        .mbCard()
    }

    private func tile<Figure: View>(_ title: String, @ViewBuilder figure: () -> Figure) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.caption, color: MB.inkSoft)
            figure()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.m)
        .mbWell()
    }

    private var feed: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(days) { (d: ActivityDay) in
                Text(d.title).mbText(.cardTitle, color: MB.ink)
                    .padding(.top, MB.Space.l).padding(.bottom, MB.Space.s)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(d.rows.enumerated()), id: \.element.id) { (i: Int, r: ActivityRow) in
                    if d.start + i < 12 {
                        row(r).mbStagger(d.start + i)
                    } else {
                        row(r)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .id(filterKey)
        .transition(.opacity)
    }

    private func row(_ r: ActivityRow) -> some View {
        let income: Bool = r.amount >= 0
        return MBRow(title: r.label, subtitle: r.subtitle) {
            MBIconView(income ? .coinIn : .coinOut, size: MB.Icon.m, color: income ? MB.gain : MB.inkSoft)
                .frame(width: 36, height: 36)
                .mbWell(radius: 18)
        } trailing: {
            Text(r.amountText).mbText(.rowFigure, color: MB.change(r.amount))
        }
    }

    private static func filter(_ rows: [ActivityRow], scope: ActivityScope?, kind: ActivityKind?, query: String) -> [ActivityRow] {
        let q: String = query.trimmingCharacters(in: .whitespaces).lowercased()
        return rows.filter { (r: ActivityRow) -> Bool in
            if let scope, r.scope != scope { return false }
            if let kind, r.kind != kind { return false }
            return q.isEmpty || r.lowerText.contains(q)
        }
    }

    private static func group(_ rows: [ActivityRow]) -> [ActivityDay] {
        var out: [ActivityDay] = []
        var last: (Int, Int?)? = nil
        for (n, r) in rows.enumerated() {
            if let l = last, l.0 == r.week, l.1 == r.day {
                out[out.count - 1].rows.append(r)
            } else {
                let text: String = r.day.map { GameCalendar.dateString(week: r.week, dayOffset: $0) } ?? "Week of " + GameCalendar.dateString(week: r.week)
                out.append(ActivityDay(id: out.count, title: text, start: n, rows: [r]))
                last = (r.week, r.day)
            }
        }
        return out
    }
}
