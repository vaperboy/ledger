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
    var customers: Int
    var effects: [String]
    var offer: String?

    static func make(_ r: DayResult) -> DayReportSummary {
        let e: GameEngine = r.engine
        let report: DayReport = r.report
        let effects: [DayEffect] = r.loop?.effects ?? []
        let headline: String = effects.first?.move ?? (report.profit > 0.5 ? "A profitable day." : report.profit < -0.5 ? "The day ran at a loss." : "A quiet day.")
        return DayReportSummary(
            id: DayResultBrief.key(e), title: "Day \(DayResultBrief.shownDay(e)) of 7", date: DayResultBrief.playedDate(e), headline: headline,
            report: report, customers: r.loop?.customers ?? r.daily.sales, effects: effects.map(\.line).filter { !$0.isEmpty },
            offer: e.dayOffer?.title)
    }

    var waiting: [String] { report.waiting + (offer.map { [$0] } ?? []) }
}

struct DayReportSections: View {
    let summary: DayReportSummary
    let currency: Currency

    @Environment(GameStore.self) private var store

    private var r: DayReport { summary.report }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            MBRecapGrid(cards: cards, currency: currency)
            if !r.costLines.isEmpty || r.booked.tax > 0.005 { costs }
            if !r.companies.isEmpty { companies }
            if !summary.effects.isEmpty || !r.good.isEmpty { list("Went well", summary.effects + r.good, dot: MB.gain, id: "day-report-good") }
            if !r.bad.isEmpty { list("Problems", r.bad, dot: MB.caution, id: "day-report-bad") }
            if !r.notes.isEmpty || !r.messages.isEmpty { list("News", r.notes + r.messages, dot: MB.brassHi, id: "day-report-news") }
            if !r.handled.isEmpty { list("Handled for you", r.handled, dot: MB.inkSoft, id: "day-report-handled") }
            needsYou
        }
    }

    private var cards: [RecapCardSummary] {
        [
            RecapCardSummary(id: "in", title: "Money in", line: "Cash received", figure: r.moneyIn, figureKind: .amount, crest: nil, isRecord: false),
            RecapCardSummary(id: "out", title: "Money out", line: "Cash paid", figure: r.moneyOut, figureKind: .cost, crest: nil, isRecord: false),
            RecapCardSummary(id: "sales", title: "Sales", line: "\(r.units) sold \u{00B7} \(summary.customers) customers", figure: r.sales, figureKind: .amount, crest: nil, isRecord: false),
            RecapCardSummary(id: "costs", title: "Costs", line: "Sales minus profit", figure: r.costs, figureKind: .cost, crest: nil, isRecord: false),
            RecapCardSummary(id: "cash", title: "Cash", line: "Change today", figure: r.cashChange, figureKind: .change, crest: nil, isRecord: false),
            RecapCardSummary(id: "worth", title: "Net worth", line: "Change today", figure: r.netWorthChange, figureKind: .change, crest: nil, isRecord: false),
        ]
    }

    private func heading(_ text: String) -> some View {
        Text(text).mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
    }

    private var costs: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            heading("Booked to the ledger today")
            VStack(spacing: 0) {
                ForEach(Array(r.costLines.enumerated()), id: \.element.id) { (n: Int, line: ReportPnL.Line) in
                    if n > 0 { MBHairline() }
                    MBRow(title: line.label, trailing: { MBMoney(amount: line.amount, currency: currency, role: .rowFigure, kind: .cost) })
                }
                if r.booked.tax > 0.005 {
                    if !r.costLines.isEmpty { MBHairline() }
                    MBRow(title: "Tax", trailing: { MBMoney(amount: r.booked.tax, currency: currency, role: .rowFigure, kind: .cost) })
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-costs")
    }

    private var companies: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            heading(r.companies.count == 1 ? "Your company" : "Your companies")
            VStack(spacing: 0) {
                ForEach(Array(r.companies.enumerated()), id: \.element.id) { (n: Int, co: DayReportCompany) in
                    if n > 0 { MBHairline() }
                    let cur: Currency = companyCurrency(co.id)
                    MBRow(title: co.name, subtitle: companyLine(co, cur), trailing: { MBMoney(amount: co.profit, currency: cur, role: .rowFigure, kind: .change) })
                        .accessibilityIdentifier("day-report-company-\(co.id)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-companies")
    }

    private func companyCurrency(_ id: Int) -> Currency {
        guard let e = store.engine, let co = e.state.company(id) else { return currency }
        return e.currency(for: co)
    }

    private func companyLine(_ co: DayReportCompany, _ cur: Currency) -> String {
        let sold: String = co.units == 1 ? "1 sold" : "\(co.units) sold"
        return sold + " \u{00B7} sales " + cur.short(co.sales) + " \u{00B7} costs " + cur.short(co.costs)
    }

    @ViewBuilder private var needsYou: some View {
        let open: [String] = summary.waiting
        VStack(alignment: .leading, spacing: MB.Space.s) {
            heading("Needs you")
            if open.isEmpty {
                Text("Nothing is waiting for you.").mbText(.caption, color: MB.inkSoft)
            } else {
                ForEach(Array(open.enumerated()), id: \.offset) { (_: Int, line: String) in
                    bullet(line, dot: MB.brass)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-waiting")
    }

    private func list(_ title: String, _ lines: [String], dot: Color, id: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            heading(title)
            ForEach(Array(lines.enumerated()), id: \.offset) { (_: Int, line: String) in
                bullet(line, dot: dot)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }

    private func bullet(_ line: String, dot: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Circle().fill(dot).frame(width: 6, height: 6)
            Text(line).mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct DayReportStage: View {
    let summary: DayReportSummary
    var onFinish: () -> Void

    @Environment(GameStore.self) private var store
    @State private var finished = false
    @AccessibilityFocusState private var titleFocused: Bool

    private var currency: Currency { store.engine?.homeCurrency ?? MBSample.currency }

    var body: some View {
        ZStack {
            MB.groundDeep.ignoresSafeArea()
            MBGround(phase: .dawn)
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    head
                    DayReportSections(summary: summary, currency: currency)
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.xxl)
                .padding(.bottom, MB.Space.l)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("day-report")
        .accessibilityAction(named: "Back to Home") { finish() }
        .onAppear { titleFocused = true }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MBStatusPill(text: summary.date, state: .mark)
                Text(summary.title).mbText(.momentTitle, color: MB.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                Text(summary.headline).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Profit today").mbText(.cardTitle, color: MB.ink)
                MBMoney(amount: summary.report.profit, currency: currency, role: .heroFigure, kind: .change)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day-report-profit")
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
