import SwiftUI
import GameCore
import Countries
import Simulation

enum ReportPage: String, CaseIterable, Hashable, Identifiable { case summary = "Summary", movements = "Transactions", bills = "Bills and payroll"; var id: String { rawValue } }

private extension GameEngine {
    func reportCurrency(companyID id: Int) -> Currency {
        if id != 0, let co = state.company(id) { return currency(for: co) }
        return homeCurrency
    }
}

/// Lets report summaries that carry a currency be compared.
extension Currency: @retroactive Equatable {
    public static func == (a: Currency, b: Currency) -> Bool { a.country == b.country && a.rate == b.rate }
}

struct MovementLine: Identifiable, Equatable {
    var id: String
    var title: String
    var caption: String
    var amount: Double
    var currency: Currency
    var balance: String?
}

struct MovementSlice: Equatable {
    var inflow = 0.0
    var outflow = 0.0
    var lines: [MovementLine] = []
}

struct MovementsSummary: Equatable {
    var currency: Currency
    var showsFigures: Bool
    var incomplete: Bool
    var kinds: [CompanyMovement.Kind]
    var counts: [CompanyMovement.Kind: Int]
    var all: MovementSlice
    var byKind: [CompanyMovement.Kind: MovementSlice]

    func slice(_ kind: CompanyMovement.Kind?) -> MovementSlice {
        guard let kind else { return all }
        return byKind[kind] ?? MovementSlice()
    }

    static func make(_ e: GameEngine, report: PeriodReport) -> MovementsSummary {
        let home = e.homeCurrency
        let moves = e.companyMovements(companyID: nil, weeks: report.firstWeek...report.lastWeek)
        let open = e.state.companies.filter { $0.isOpenOrClosed }
        let single = open.allSatisfy { e.currency(for: $0).country.currencyCode == home.country.currencyCode }
        let incomplete = open.contains { co in
            let tx = co.transactions
            return tx.count >= GameEngine.movementsKept && (tx.last?["w"].int ?? 0) > report.firstWeek
        }
        func line(_ m: CompanyMovement) -> MovementLine {
            let cur = e.reportCurrency(companyID: m.companyID)
            return MovementLine(id: m.id, title: m.label, caption: m.companyName + " · " + GameCalendar.dateString(week: m.week), amount: m.amount, currency: cur,
                                balance: m.balanceAfter.map { cur.short($0).tidyMoney })
        }
        func add(_ s: inout MovementSlice, _ m: CompanyMovement) {
            if m.amount > 0 { s.inflow += m.amount } else { s.outflow -= m.amount }
            s.lines.append(line(m))
        }
        var all = MovementSlice()
        var byKind: [CompanyMovement.Kind: MovementSlice] = [:]
        var counts: [CompanyMovement.Kind: Int] = [:]
        for m in moves {
            add(&all, m)
            add(&byKind[m.kind, default: MovementSlice()], m)
            counts[m.kind, default: 0] += 1
        }
        return MovementsSummary(currency: home, showsFigures: single, incomplete: incomplete,
                                kinds: CompanyMovement.Kind.allCases.filter { (counts[$0] ?? 0) > 0 }, counts: counts, all: all, byKind: byKind)
    }
}

struct ReportMovements: View {
    @Environment(GameStore.self) var store
    var reportID: Int
    var kind: ReportKind
    @State private var summary: MovementsSummary?
    @State private var filter: CompanyMovement.Kind?
    @State private var limit = 40

    var body: some View {
        MBScroll {
            if let summary {
                content(summary, summary.slice(filter))
            }
        }
        .task(id: store.revision) { build() }
    }

    private func build() {
        let all: [PeriodReport] = store.memo("reports." + kind.rawValue) { (g: GameEngine) -> [PeriodReport] in g.reports(kind) } ?? []
        guard let e = store.engine, let r = all.first(where: { $0.id == reportID }) else { return }
        summary = MovementsSummary.make(e, report: r)
    }

    @ViewBuilder private func content(_ s: MovementsSummary, _ slice: MovementSlice) -> some View {
        if s.showsFigures {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
                figure("Money in") { MBMoney(amount: slice.inflow, currency: s.currency, role: .cardFigure, kind: .change) }
                figure("Money out") { MBMoney(amount: -slice.outflow, currency: s.currency, role: .cardFigure, kind: .change) }
                figure("Movements") { Text("\(slice.lines.count)").mbText(.cardFigure, color: MB.inkBright).monospacedDigit() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                MBChip(title: "All · \(s.all.lines.count)", isSelected: filter == nil) { select(nil) }
                ForEach(s.kinds, id: \.self) { k in
                    MBChip(title: "\(k.title) · \(s.counts[k] ?? 0)", isSelected: filter == k) { select(k) }
                }
            }
        }
        .scrollIndicators(.hidden)
        if slice.lines.isEmpty {
            MBEmptyState(drawing: .glyph(.emptyTray),
                         title: s.all.lines.isEmpty ? "Nothing moved in this period, or it is older than what the companies keep." : "Nothing of this kind in this period.")
        } else {
            let shown = Array(slice.lines.prefix(limit))
            LazyVStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, m in
                    if i > 0 { MBHairline() }
                    MBRow(title: m.title, subtitle: m.caption) {
                        VStack(alignment: .trailing, spacing: 2) {
                            MBMoney(amount: m.amount, currency: m.currency, role: .rowFigure, kind: .change)
                            if let balance = m.balance { Text("Balance " + balance).mbText(.micro, color: MB.inkFaint) }
                        }
                    }
                    .mbStagger(i)
                    .onAppear { if i == shown.count - 1 && slice.lines.count > limit { limit += 40 } }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
        Text(s.incomplete ? "Only each company's latest \(GameEngine.movementsKept) movements are kept, so this period may be incomplete. Sales and daily costs are in the profit and loss."
             : "Payroll, bills, tax, owner money and one-off payments. Sales and daily costs are in the profit and loss.")
            .mbText(.caption, color: MB.inkFaint)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func select(_ k: CompanyMovement.Kind?) {
        filter = k
        limit = 40
    }

    private func figure<V: View>(_ label: String, @ViewBuilder value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            value()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct BillLine: Identifiable, Equatable {
    var id: String
    var title: String
    var caption: String
    var amount: Double
    var currency: Currency
    var pill: String?
    var pillState: MBStatusPill.State
    var date: String
}

struct BillsSummary: Equatable {
    var currency: Currency
    var due: Double
    var cash: Double
    var shortfall: Double
    var upcoming: [BillLine]
    var paid: [BillLine]
    var noun: String
    var range: String

    static func make(_ e: GameEngine, report: PeriodReport) -> BillsSummary {
        let o = e.financeOverview(companyID: nil)
        let moves = e.companyMovements(companyID: nil, weeks: report.firstWeek...report.lastWeek)
            .filter { [CompanyMovement.Kind.payroll, .bills, .tax].contains($0.kind) }
        let upcoming = o.upcoming.map { u -> BillLine in
            let soon = u.daysAway <= 7
            let pill = u.daysAway <= 0 ? "Due now" : u.daysAway == 1 ? "Tomorrow" : u.dateText
            return BillLine(id: u.id, title: u.title.tidyMoney, caption: u.detail.tidyMoney, amount: u.amount, currency: e.reportCurrency(companyID: u.companyID),
                            pill: soon ? pill : nil, pillState: .tight, date: soon ? "" : "\(u.dateText) · \(u.daysAway) days")
        }
        let paid = moves.map { m in
            BillLine(id: m.id, title: m.label, caption: m.companyName + " · " + m.kind.title + " · " + GameCalendar.dateString(week: m.week), amount: m.amount,
                     currency: e.reportCurrency(companyID: m.companyID), pill: "Paid", pillState: .ok, date: "")
        }
        return BillsSummary(currency: e.homeCurrency, due: o.dueWithin30Days, cash: o.cashAvailable, shortfall: o.shortfall,
                            upcoming: upcoming, paid: paid, noun: report.kind.noun, range: report.range)
    }
}

struct ReportBills: View {
    @Environment(GameStore.self) var store
    var reportID: Int
    var kind: ReportKind
    @State private var summary: BillsSummary?

    var body: some View {
        MBScroll {
            if let summary { content(summary) }
        }
        .task(id: store.revision) { build() }
    }

    private func build() {
        let all: [PeriodReport] = store.memo("reports." + kind.rawValue) { (g: GameEngine) -> [PeriodReport] in g.reports(kind) } ?? []
        guard let e = store.engine, let r = all.first(where: { $0.id == reportID }) else { return }
        summary = BillsSummary.make(e, report: r)
    }

    @ViewBuilder private func content(_ s: BillsSummary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
            figure("Due in 30 days") { MBMoney(amount: s.due, currency: s.currency, role: .cardFigure) }
            figure("Your cash") { MBMoney(amount: s.cash, currency: s.currency, role: .cardFigure) }
            figure("Short by") {
                if s.shortfall > 0 {
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        MBMoney(amount: -s.shortfall, currency: s.currency, role: .cardFigure, kind: .change)
                        MBStatusPill(text: "Short", state: .bad)
                    }
                } else {
                    Text("–").mbText(.cardFigure, color: MB.inkBright)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        section("Coming due", count: "\(s.upcoming.count)", lines: s.upcoming, empty: "Nothing is due: no payroll, bills, tax or loan instalments are waiting.")
        section("Paid in this " + s.noun, count: s.range, lines: s.paid, empty: "No payroll, rent, bills or tax were paid by the companies in this period.")
    }

    @ViewBuilder private func section(_ title: String, count: String, lines: [BillLine], empty: String) -> some View {
        if lines.isEmpty {
            MBEmptyState(drawing: .glyph(.emptyTray), title: empty)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).mbText(.cardTitle, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text(count).mbText(.caption, color: MB.inkFaint)
                }
                .padding(.bottom, MB.Space.s)
                ForEach(Array(lines.enumerated()), id: \.element.id) { i, b in
                    if i > 0 { MBHairline() }
                    MBRow(title: b.title, subtitle: b.caption) {
                        VStack(alignment: .trailing, spacing: MB.Space.xs) {
                            MBMoney(amount: b.amount, currency: b.currency, role: .rowFigure, kind: b.pillState == .ok ? .change : .amount)
                            if let pill = b.pill {
                                MBStatusPill(text: pill, state: b.pillState)
                            } else if !b.date.isEmpty {
                                Text(b.date).mbText(.micro, color: MB.inkFaint)
                            }
                        }
                    }
                    .mbStagger(i)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func figure<V: View>(_ label: String, @ViewBuilder value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            value()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
