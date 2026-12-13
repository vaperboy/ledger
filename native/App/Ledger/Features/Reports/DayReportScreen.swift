import SwiftUI
import Countries
import GameCore
import Simulation

struct DayReportSummary: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var date: String
    var headline: String
    var report: DayReport

    static func make(_ r: DayResult) -> DayReportSummary {
        let e: GameEngine = r.engine
        let report: DayReport = r.report
        let effects: [DayEffect] = r.loop?.effects ?? []
        let headline: String = effects.first?.move ?? (report.profit > 0.5 ? "A profitable day." : report.profit < -0.5 ? "The day ran at a loss." : "A quiet day.")
        return DayReportSummary(id: DayResultBrief.key(e), title: "Day \(DayResultBrief.shownDay(e)) of 7", date: DayResultBrief.playedDate(e), headline: headline, report: report)
    }
}

private enum DayReportMetrics {
    static let figureColumn: CGFloat = 54
}

struct DayReportTable: View {
    let summary: DayReportSummary
    let homeCurrency: Currency
    var counting = true
    var companyCurrency: (DayReportCompany) -> Currency
    var onSelect: ((DayReportCompany) -> Void)? = nil
    @State private var totalPulse = false

    private var r: DayReport { summary.report }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            columnHeads
            ForEach(Array(r.companies.enumerated()), id: \.element.id) { (n: Int, co: DayReportCompany) in
                MBHairline()
                line(co).mbStagger(n)
            }
            MBHairline()
            totalLine
            MBHairline()
            balanceLine
        }
        .padding(.horizontal, MB.Space.l)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-table")
        .task {
            guard counting else { return }
            await MBMotion.sleep(0.9)
            totalPulse.toggle()
        }
    }

    private var columnHeads: some View {
        HStack(spacing: MB.Space.xs) {
            Spacer(minLength: 0)
            ForEach(["Earned", "Cost", "Result"], id: \.self) { (title: String) in
                Text(title).mbText(.micro, color: MB.inkSoft).frame(width: DayReportMetrics.figureColumn, alignment: .trailing)
            }
        }
        .padding(.vertical, MB.Space.s)
        .accessibilityHidden(true)
    }

    private func figure(_ value: Double, _ currency: Currency, _ color: Color, role: MBTextRole = .smallFigure) -> some View {
        MBRollingFigure(value: value, format: { (v: Double) -> String in currency.short(v) }, tint: color, start: counting ? .zero : .previous)
            .mbText(role)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: DayReportMetrics.figureColumn, alignment: .trailing)
    }

    @ViewBuilder private func line(_ co: DayReportCompany) -> some View {
        let cur: Currency = companyCurrency(co)
        let row = HStack(spacing: MB.Space.xs) {
            Text(co.name).mbText(.name, color: MB.ink).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            figure(co.sales, cur, MB.inkBright)
            figure(co.costs, cur, MB.ink)
            figure(co.profit, cur, MB.change(co.profit))
            if onSelect != nil { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint) }
        }
        .frame(minHeight: MB.Space.row)
        .contentShape(Rectangle())
        if let onSelect {
            Button { MBHaptics.play(.tick); onSelect(co) } label: { row }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityLabel(co.name + ", earned " + cur.short(co.sales) + ", cost " + cur.short(co.costs) + ", result " + cur.short(co.profit))
                .accessibilityIdentifier("day-report-company-\(co.id)")
        } else {
            row.accessibilityElement(children: .combine).accessibilityIdentifier("day-report-company-\(co.id)")
        }
    }

    private var totalLine: some View {
        HStack(spacing: MB.Space.xs) {
            Text("Day total").mbText(.bodyStrong, color: MB.inkBright).frame(maxWidth: .infinity, alignment: .leading)
            figure(r.sales, homeCurrency, MB.inkBright)
            figure(r.costs, homeCurrency, MB.ink)
            figure(r.profit, homeCurrency, MB.change(r.profit))
                .mbSuccessPulse(totalPulse)
            if onSelect != nil { Color.clear.frame(width: MB.Icon.s, height: 1) }
        }
        .frame(minHeight: MB.Space.row)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("day-report-total")
    }

    private var balanceLine: some View {
        HStack {
            Text("Account balance").mbText(.name, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            MBMoney(amount: r.cashEnd, currency: homeCurrency, role: .cardFigure, kind: .amount, countsUp: true)
        }
        .frame(minHeight: MB.Space.row)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("day-report-balance")
    }
}

struct DayReportCompanyDetail: View {
    let company: DayReportCompany
    let currency: Currency

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(company.name).mbText(.momentTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                Text(company.units == 1 ? "1 sold" : "\(company.units) sold").mbText(.caption, color: MB.inkSoft)
            }
            VStack(spacing: 0) {
                figureRow("Earned", company.sales, .amount)
                MBHairline()
                figureRow("Cost", company.costs, .cost)
                MBHairline()
                figureRow("Result", company.profit, .change)
                MBHairline()
                figureRow("Cash moved", company.cashChange, .change)
            }
            .padding(.horizontal, MB.Space.l)
            .mbCard()
            let lines: [ReportPnL.Line] = company.booked.costLines.filter { $0.amount > 0.005 }
            if !lines.isEmpty || company.booked.tax > 0.005 {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Booked to the ledger").mbText(.cardTitle, color: MB.ink)
                    ForEach(lines, id: \.id) { (line: ReportPnL.Line) in
                        MBRow(title: line.label, trailing: { MBMoney(amount: line.amount, currency: currency, role: .rowFigure, kind: .cost, countsUp: true) })
                    }
                    if company.booked.tax > 0.005 {
                        MBRow(title: "Tax", trailing: { MBMoney(amount: company.booked.tax, currency: currency, role: .rowFigure, kind: .cost, countsUp: true) })
                    }
                }
                .padding(.horizontal, MB.Space.l)
                .padding(.vertical, MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
            }
        }
        .accessibilityIdentifier("day-report-detail")
    }

    private func figureRow(_ title: String, _ amount: Double, _ kind: MBMoneyKind) -> some View {
        MBRow(title: title, trailing: { MBMoney(amount: amount, currency: currency, role: .rowFigure, kind: kind, countsUp: true) })
    }
}

struct DayReportStage: View {
    let summary: DayReportSummary
    var onFinish: () -> Void

    @Environment(GameStore.self) private var store
    @State private var finished = false
    @State private var selected: DayReportCompany?
    @AccessibilityFocusState private var titleFocused: Bool

    private var home: Currency { store.engine?.homeCurrency ?? MBSample.currency }

    private func currency(of co: DayReportCompany) -> Currency {
        guard let e = store.engine, let c = e.state.company(co.id) else { return home }
        return e.currency(for: c)
    }

    var body: some View {
        ZStack {
            MB.groundDeep.ignoresSafeArea()
            MBGround(phase: .dawn)
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    if let co = selected {
                        Button { selected = nil } label: { Text("\u{2039} Day report") }
                            .buttonStyle(MBQuietButtonStyle())
                            .accessibilityIdentifier("day-report-back")
                        DayReportCompanyDetail(company: co, currency: currency(of: co))
                    } else {
                        head
                        DayReportTable(summary: summary, homeCurrency: home, companyCurrency: currency(of:), onSelect: { (co: DayReportCompany) in selected = co })
                    }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.xxl)
                .padding(.bottom, MB.Space.l)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        }
        .animation(MBMotion.fade, value: selected?.id)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("day-report")
        .accessibilityAction(named: "Back to Home") { finish() }
        .onAppear { titleFocused = true }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBStatusPill(text: summary.date, state: .mark)
            Text(summary.title).mbText(.momentTitle, color: MB.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
            Text(summary.headline).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("day-report-headline")
        }
    }

    private var foot: some View {
        Button("Back to Home") { finish() }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("report-continue")
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: .infinity)
            .background(MB.groundDeep.ignoresSafeArea())
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }
}

struct DayReportHost: ViewModifier {
    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var leaving = false

    private var current: DayReportSummary? { store.events.alarmPending ? nil : store.dayReport }

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    if let s = current {
                        DayReportStage(summary: s, onFinish: { finish() })
                            .id(s.id)
                            .opacity(leaving ? 0 : 1)
                            .transition(.opacity)
                            .task(id: s.id) {
                                leaving = false
                                MBHaptics.play(.figureLand)
                            }
                    }
                }
                .animation(MBMotion.timed(.easeOut, reduceMotion ? 0.15 : 0.25), value: current?.id)
                .animation(MBMotion.timed(.easeOut, reduceMotion ? 0.15 : 0.25), value: leaving)
            }
    }

    private func finish() {
        guard !leaving else { return }
        leaving = true
        MBHaptics.play(.close)
        Task { @MainActor in
            await MBMotion.sleep(reduceMotion ? 0.15 : 0.25)
            store.finishDayReport()
        }
    }
}
