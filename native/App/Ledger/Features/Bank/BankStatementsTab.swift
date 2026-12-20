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
    @State private var kind: ReportKind = .week
    @State private var back = 0
    @State private var yearlyCosts = false
    @State private var direction: Int = 0

    var body: some View {
        VStack(spacing: MB.Space.gutter) {
            MBSegmented(selection: $kind, items: ReportKind.allCases, title: { $0.title }, style: .tabs, label: "Statement period")
                .onChange(of: kind) { _, _ in back = 0 }
            if let s = store.summary("bank.statement.\(kind.rawValue).\(back)", { BankStatementSummary.make($0, kind: kind, back: back) }) {
                statement(s)
            }
            if let c = store.summary("bank.costs", { BankCostsSummary.make($0) }) {
                costs(c)
            }
        }
    }

    @ViewBuilder private func statement(_ s: BankStatementSummary) -> some View {
        if s.hasStatement {
            VStack(spacing: MB.Space.gutter) {
                header(s)
                tiles(s)
                ledger(s)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity)
            .mbCard()
        } else {
            MBEmptyState(drawing: .emptyReports,
                         title: "No \(kind.rawValue) has closed yet. The first statement appears at the end of the first \(kind.rawValue).",
                         action: nil)
                .padding(MB.Space.l)
                .frame(maxWidth: .infinity)
                .mbCard()
        }
    }

    private var slide: AnyTransition {
        .asymmetric(insertion: .opacity.combined(with: .offset(x: direction < 0 ? -24 : 24)),
                    removal: .opacity.combined(with: .offset(x: direction < 0 ? 24 : -24)))
    }

    private func header(_ s: BankStatementSummary) -> some View {
        HStack {
            MBRoundButton(icon: .back, label: "Earlier statement") {
                direction = -1
                withAnimation(MBMotion.enter) { back += 1 }
            }
            .disabled(back >= s.count - 1)
            .accessibilityIdentifier("bank-statement-earlier")
            Spacer(minLength: MB.Space.s)
            VStack(spacing: MB.Space.xxs) {
                Text(s.title).mbText(.cardTitle)
                Text(s.range).mbText(.caption)
            }
            .id(back)
            .transition(slide)
            Spacer(minLength: MB.Space.s)
            MBRoundButton(icon: .chevron, label: "Later statement") {
                direction = 1
                withAnimation(MBMotion.enter) { back -= 1 }
            }
            .disabled(back == 0)
            .accessibilityIdentifier("bank-statement-later")
        }
    }

    private func tiles(_ s: BankStatementSummary) -> some View {
        Grid(horizontalSpacing: MB.Space.m, verticalSpacing: MB.Space.m) {
            GridRow {
                tile("Opening", s.opening, s.currency, kind: .amount, tint: nil)
                tile("Money in", s.moneyIn, s.currency, kind: .change, tint: nil)
            }
            GridRow {
                tile("Money out", s.moneyOut, s.currency, kind: .cost, tint: nil)
                tile("Closing", s.closing, s.currency, kind: .amount, tint: s.closing < 0 ? MB.loss : nil)
            }
        }
    }

    private func tile(_ label: String, _ value: Double, _ currency: Currency, kind: MBMoney.Kind, tint: Color?) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.caption)
            MBRollingFigure(value: value, currency: currency, role: .cardFigure, kind: kind, tint: tint, feedback: false)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbWell()
    }

    @ViewBuilder private func ledger(_ s: BankStatementSummary) -> some View {
        VStack(spacing: MB.Space.s) {
            if s.lines.isEmpty {
                MBEmptyState(drawing: .emptyStatements, title: "No movements kept for this period.", action: nil)
                    .frame(maxWidth: .infinity)
                    .mbCard()
                    .accessibilityIdentifier("empty-statements")
            } else {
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
            if let more = s.moreText { Text(more).mbText(.caption) }
        }
        .id(back)
        .transition(slide)
    }

    @ViewBuilder private func costs(_ c: BankCostsSummary) -> some View {
        let lines: [FinanceLine] = yearlyCosts ? c.year : c.month
        let total: Double = yearlyCosts ? c.yearTotal : c.monthTotal
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            HStack {
                Text("Where the money goes").mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                MBSegmented(selection: $yearlyCosts, items: [false, true], title: { $0 ? "This year" : "This month" },
                            style: .range, label: "Costs period")
            }
            if lines.isEmpty {
                MBEmptyState.nothingYet(title: "No costs booked yet.", action: nil)
            } else {
                let slices = Self.slices(lines)
                HStack(spacing: MB.Space.gutter) {
                    MBDonut(slices: slices, centre: c.currency.compact(total), centreCaption: "Total")
                    VStack(spacing: MB.Space.snug) {
                        ForEach(slices) { slice in
                            HStack(spacing: MB.Space.snug) {
                                Circle().fill(slice.color).frame(width: 6, height: 6)
                                Text(slice.label).mbText(.caption)
                                Spacer(minLength: 4)
                                Text("\(Figures.percent((total > 0 ? (slice.value / total * 100).rounded() : 0) / 100, decimals: 0))")
                                    .mbText(.micro).monospacedDigit()
                            }
                        }
                    }
                }
                VStack(spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.element.id) { n, l in
                        if n > 0 { MBHairline() }
                        MBRow(title: l.label) {
                            MBMoney(amount: l.amount, currency: c.currency, role: .rowFigure, kind: .cost)
                        }
                    }
                }
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private static func slices(_ lines: [FinanceLine]) -> [MBDonut.Slice] {
        let colors: [Color] = [MB.brassHi, MB.info, MB.gain, MB.series4, MB.series5]
        let sorted = lines.sorted { $0.amount > $1.amount }
        var out: [MBDonut.Slice] = sorted.prefix(5).enumerated().map { n, l in
            MBDonut.Slice(id: l.id, label: l.label, value: l.amount, color: colors[n])
        }
        let rest = sorted.dropFirst(5).reduce(0) { $0 + $1.amount }
        if rest > 0 { out.append(MBDonut.Slice(id: "other", label: "Other", value: rest, color: MB.inkFaint)) }
        return out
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
            MBIconView(line.icon, size: MB.Icon.s, color: MB.inkSoft)
                .frame(width: 36, height: 36)
                .mbWell(radius: 18)
        } trailing: {
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                MBMoney(amount: line.amount, currency: currency, role: .rowFigure, kind: .change)
                if let b = line.balance {
                    Text("Balance " + currency.compact(b)).mbText(.micro)
                }
            }
        }
    }
}

struct BankRecentSummary: ScreenSummary {
    let currency: Currency
    let lines: [StatementLineSummary]

    static func make(_ e: GameEngine) -> BankRecentSummary {
        BankRecentSummary(currency: e.homeCurrency, lines: e.bankTransactions(.personal, limit: 8).map {
            StatementLineSummary(id: $0.id, label: $0.label, dateText: $0.dateText, amount: $0.amount,
                                 icon: BankTxGlyphs.icon($0.category, inflow: $0.amount >= 0), balance: nil)
        })
    }
}

struct BankRecentList: View {
    @Environment(GameStore.self) var store

    var body: some View {
        if let s = store.summary("bank.recent", { BankRecentSummary.make($0) }) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Latest movements").mbText(.cardTitle)
                if s.lines.isEmpty {
                    MBEmptyState.nothingYet(title: "Nothing has moved yet. Play a day and it shows here.", action: nil)
                } else {
                    ForEach(Array(s.lines.enumerated()), id: \.element.id) { n, line in
                        if n > 0 { MBHairline() }
                        Button { MBHaptics.play(.tick); store.push(.bankTransaction(line.id)) } label: {
                            BankTransactionRow(line: line, currency: s.currency)
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("bank-recent-\(n)")
                    }
                }
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }
}
