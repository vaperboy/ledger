import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct StatementLineSummary: Equatable, Sendable, Identifiable {
    let id: String
    let label: String
    let dateText: String
    let amount: Double
    let icon: MBIcon
    var balance: Double?
}

struct BankStatementSummary: ScreenSummary {
    let count: Int
    let title: String
    let range: String
    let opening: Double
    let moneyIn: Double
    let moneyOut: Double
    let closing: Double
    let currency: Currency
    let lines: [StatementLineSummary]
    let moreText: String?
    let hasStatement: Bool

    static func make(_ e: GameEngine, kind: ReportKind, back: Int) -> BankStatementSummary {
        let all: [PeriodReport] = e.reports(kind)
        let index: Int = max(0, all.count - 1 - back)
        let reportID: Int? = all.indices.contains(index) ? all[index].id : nil
        let currency: Currency = e.homeCurrency
        guard let s = e.bankStatement(.personal, kind: kind, reportID: reportID) else {
            return BankStatementSummary(count: all.count, title: "", range: "", opening: 0, moneyIn: 0, moneyOut: 0, closing: 0,
                                        currency: currency, lines: [], moreText: nil, hasStatement: false)
        }
        var running: Double = s.closing
        var lines: [StatementLineSummary] = []
        for t in s.lines.prefix(200) {
            lines.append(StatementLineSummary(id: t.id, label: t.label, dateText: t.dateText, amount: t.amount,
                                              icon: BankTxGlyphs.icon(t.category, inflow: t.amount >= 0), balance: running))
            running -= t.amount
        }
        if abs(running - s.opening) > 1 {
            for i in lines.indices { lines[i].balance = nil }
        }
        let more: String? = s.lines.count > 200 ? "The latest 200 of \(s.lines.count) movements." : nil
        return BankStatementSummary(count: all.count, title: s.title, range: s.range, opening: s.opening, moneyIn: s.moneyIn,
                                    moneyOut: s.moneyOut, closing: s.closing, currency: currency, lines: lines, moreText: more,
                                    hasStatement: true)
    }
}

struct BankCostsSummary: ScreenSummary {
    let month: [FinanceLine]
    let monthTotal: Double
    let year: [FinanceLine]
    let yearTotal: Double
    let currency: Currency

    static func make(_ e: GameEngine) -> BankCostsSummary {
        let o = e.financeOverview()
        return BankCostsSummary(month: o.costsThisMonth, monthTotal: o.costTotalThisMonth, year: o.costsThisYear,
                                yearTotal: o.costTotalThisYear, currency: e.homeCurrency)
    }
}

struct BankStatementsTab: View {
    @Environment(GameStore.self) var store
    var active: Bool
    var openGiving: () -> Void
    @State private var kind: ReportKind = .week
    @State private var back = 0
    @State private var yearlyCosts = false
    @State private var direction: Int = 0

    var body: some View {
        let s: BankStatementSummary? = store.summary("bank.statement.\(kind.rawValue).\(back)", { BankStatementSummary.make($0, kind: kind, back: back) })
        BankPage(active: active) {
            hero(s)
        } sheet: {
            sheet(s)
        }
    }

    @ViewBuilder private func hero(_ s: BankStatementSummary?) -> some View {
        MBSegmented(selection: $kind, items: ReportKind.allCases, title: { $0.title }, style: .tabs, label: "Statement period")
            .onChange(of: kind) { _, _ in back = 0 }
        if let s, s.hasStatement {
            header(s)
        }
    }

    @ViewBuilder private func sheet(_ s: BankStatementSummary?) -> some View {
        if let s {
            if s.hasStatement {
                figures(s)
            } else {
                MBEmptyState(drawing: .emptyReports,
                             title: "No \(kind.rawValue) has closed yet. The first statement appears at the end of the first \(kind.rawValue).",
                             action: nil)
                    .frame(maxWidth: .infinity)
            }
        }
        if let c = store.summary("bank.costs", { BankCostsSummary.make($0) }) {
            costs(c)
        }
        if let s, s.hasStatement {
            ledger(s)
        }
        givingRow
    }

    private var givingRow: some View {
        Button { openGiving() } label: {
            MBRow(title: "Giving back", subtitle: "Gifts to causes you choose", chevron: true, leading: { MBIconWell(icon: .gift) })
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("bank-giving")
    }

    private var slide: AnyTransition {
        .asymmetric(insertion: .opacity.combined(with: .offset(x: direction < 0 ? -24 : 24)),
                    removal: .opacity.combined(with: .offset(x: direction < 0 ? 24 : -24)))
    }

    private func header(_ s: BankStatementSummary) -> some View {
        let net: Double = s.moneyIn - s.moneyOut
        return HStack(alignment: .center, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Money in minus money out").mbText(.body, color: MB.inkSoft)
                MBMoney(amount: net, currency: s.currency, role: .dashFigure, kind: .change, tint: net < 0 ? MB.loss : MB.ink)
                Text(s.title + " · " + s.range).mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .id(back)
            .transition(slide)
            MBRoundButton(icon: .back, label: "Earlier statement") {
                direction = -1
                withAnimation(MBMotion.enter) { back += 1 }
            }
            .disabled(back >= s.count - 1)
            .accessibilityIdentifier("bank-statement-earlier")
            MBRoundButton(icon: .chevron, label: "Later statement") {
                direction = 1
                withAnimation(MBMotion.enter) { back -= 1 }
            }
            .disabled(back == 0)
            .accessibilityIdentifier("bank-statement-later")
        }
    }

    private func figures(_ s: BankStatementSummary) -> some View {
        MBFigureGrid(items: [
            MBFigureItem(label: "Opening", value: s.currency.compact(s.opening)),
            MBFigureItem(label: "In", value: s.currency.compact(s.moneyIn), tint: MB.gain),
            MBFigureItem(label: "Out", value: s.currency.compact(s.moneyOut)),
            MBFigureItem(label: "Closing", value: s.currency.compact(s.closing), tint: s.closing < 0 ? MB.loss : MB.ink),
        ], columns: 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bank-statement-figures")
    }

    @ViewBuilder private func ledger(_ s: BankStatementSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if s.lines.isEmpty {
                MBEmptyState(drawing: .emptyStatements, title: "No movements kept for this period.", action: nil)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("empty-statements")
            } else {
                BankSection("Movements") {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(s.lines.enumerated()), id: \.element.id) { n, line in
                            if n > 0 { MBHairline() }
                            Button { MBHaptics.play(.tick); store.push(.bankTransaction(line.id)) } label: {
                                BankTransactionRow(line: line, currency: s.currency)
                            }
                            .buttonStyle(MBPressStyle())
                            .accessibilityIdentifier("bank-line-\(n)")
                            .modifier(RowEntry(index: n))
                        }
                    }
                }
            }
            if let more = s.moreText { Text(more).mbText(.caption) }
        }
        .id(back)
        .transition(slide)
    }

    private func costs(_ c: BankCostsSummary) -> some View {
        let lines: [FinanceLine] = (yearlyCosts ? c.year : c.month).sorted { $0.amount > $1.amount }
        let total: Double = yearlyCosts ? c.yearTotal : c.monthTotal
        let largest: Double = lines.first?.amount ?? 0
        return BankSection(title: "Where the money goes", trailing: {
            Text(c.currency.compact(total)).mbText(.caption, color: MB.inkSoft)
        }) {
            MBSegmented(selection: $yearlyCosts, items: [false, true], title: { $0 ? "This year" : "This month" },
                        style: .range, label: "Costs period")
            if lines.isEmpty {
                MBEmptyState.nothingYet(title: "No costs booked yet.", action: nil)
            } else {
                ForEach(lines) { (l: FinanceLine) in
                    MBMeterRow(title: l.label, value: c.currency.compact(l.amount) + " " + Figures.percent(total > 0 ? l.amount / total : 0, decimals: 0),
                               fraction: largest > 0 ? l.amount / largest : 0)
                        .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private struct RowEntry: ViewModifier {
    let index: Int

    @ViewBuilder func body(content: Content) -> some View {
        if index < 12 { content.mbStagger(index) } else { content }
    }
}

struct BankTransactionRow: View {
    let line: StatementLineSummary
    let currency: Currency

    var body: some View {
        MBRow(title: line.label, subtitle: line.dateText) {
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                MBMoney(amount: line.amount, currency: currency, role: .rowFigure, kind: .change, tint: line.amount < 0 ? MB.ink : nil)
                if let b = line.balance {
                    Text("Balance " + currency.compact(b)).mbText(.micro)
                }
            }
        }
        .frame(minHeight: BankMetrics.rowHeight)
    }
}

struct BankRecentLine: Equatable, Sendable, Identifiable {
    let id: String
    let title: String
    let reason: String
    let amount: Double
    let isToday: Bool

    static func words(label: String, dateText: String) -> (title: String, reason: String) {
        let parts: [String] = label.components(separatedBy: " \u{00B7} ")
        guard parts.count > 1, let who = parts.last else { return (label, dateText) }
        return (who, parts.dropLast().joined(separator: " \u{00B7} "))
    }
}

struct BankRecentSummary: ScreenSummary {
    let currency: Currency
    let lines: [BankRecentLine]

    static func make(_ e: GameEngine) -> BankRecentSummary {
        BankRecentSummary(currency: e.homeCurrency, lines: e.bankTransactions(.personal, limit: 8).map { (t: BankTransaction) -> BankRecentLine in
            let words = BankRecentLine.words(label: t.label, dateText: t.dateText)
            return BankRecentLine(id: t.id, title: words.title, reason: words.reason, amount: t.amount,
                                  isToday: t.week == e.state.week && t.day == e.state.day)
        })
    }
}

struct BankRecentList: View {
    var seeAll: () -> Void
    @Environment(GameStore.self) var store

    var body: some View {
        if let s = store.summary("bank.recent", { BankRecentSummary.make($0) }) {
            let today: [BankRecentLine] = s.lines.filter(\.isToday)
            let earlier: [BankRecentLine] = s.lines.filter { !$0.isToday }
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if !today.isEmpty { section("Today", today, s.currency, offset: 0, more: true) }
                if !earlier.isEmpty { section(today.isEmpty ? "Latest" : "Earlier", earlier, s.currency, offset: today.count, more: today.isEmpty) }
                if s.lines.isEmpty {
                    BankSection("Today") {
                        MBEmptyState.nothingYet(title: "Nothing has moved yet. Play a day and it shows here.", action: nil)
                    }
                }
            }
        }
    }

    private func section(_ title: String, _ lines: [BankRecentLine], _ currency: Currency, offset: Int, more: Bool) -> some View {
        BankSection(title: title, trailing: {
            if more {
                Button { seeAll() } label: {
                    Text("See all").frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch, alignment: .trailing).contentShape(Rectangle())
                }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .accessibilityIdentifier("bank-see-all")
            }
        }) {
            MBRowStack(inset: 0) {
                ForEach(Array(lines.enumerated()), id: \.element.id) { (pair: (offset: Int, element: BankRecentLine)) in
                    row(pair.element, currency, index: offset + pair.offset)
                }
            }
        }
    }

    private func row(_ line: BankRecentLine, _ currency: Currency, index: Int) -> some View {
        Button { MBHaptics.play(.tick); store.push(.bankTransaction(line.id)) } label: {
            MBRow(title: line.title, subtitle: line.reason) {
                MBMoney(amount: line.amount, currency: currency, role: .rowFigure, kind: .change, tint: line.amount < 0 ? MB.ink : nil)
            }
            .frame(minHeight: BankMetrics.rowHeight)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("bank-recent-\(index)")
    }
}
