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

struct DayReportTable: View {
    let summary: DayReportSummary
    let homeCurrency: Currency
    var counting = true
    var companyCurrency: (DayReportCompany) -> Currency
    var onSelect: ((DayReportCompany) -> Void)? = nil
    @Environment(GameStore.self) private var store: GameStore?
    @State private var totalPulse = false

    private var r: DayReport { summary.report }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            totalCard
            if !r.companies.isEmpty { businessCard }
            balanceCard
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-table")
        .task {
            guard counting else { return }
            await MBMotion.sleep(0.9)
            totalPulse.toggle()
        }
    }

    private func art(_ co: DayReportCompany) -> MBArtKey? {
        store?.engine.map { (e: GameEngine) -> MBArtKey in EmpireArt.company(co.id, in: e) }
    }

    private func figure(_ title: String, _ value: Double, _ kind: MBMoneyKind) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.caption, color: MB.inkSoft)
            MBMoney(amount: value, currency: homeCurrency, role: .bigFigure, kind: kind, countsUp: counting)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var totalCard: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Result of the day").mbText(.cardTitle, color: MB.ink)
                MBMoney(amount: r.profit, currency: homeCurrency, role: .heroFigure, kind: .change, countsUp: counting)
                    .mbSuccessPulse(totalPulse)
            }
            MBHairline()
            HStack(alignment: .top, spacing: MB.Space.m) {
                figure("Earned", r.sales, .amount)
                figure("Cost", r.costs, .cost)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("day-report-total")
    }

    private var businessCard: some View {
        MBRowStack {
            ForEach(Array(r.companies.enumerated()), id: \.element.id) { (n: Int, co: DayReportCompany) in
                line(co).mbStagger(n)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func line(_ co: DayReportCompany) -> some View {
        let cur: Currency = companyCurrency(co)
        let row = MBRow(title: co.name, chevron: onSelect != nil, leading: {
            MBCrestWell(art: art(co), size: .s44, label: co.name)
        }, trailing: {
            MBMoney(amount: co.profit, currency: cur, role: .rowFigure, kind: .change, countsUp: counting)
        })
        if let onSelect {
            Button { MBHaptics.play(.tick); onSelect(co) } label: { row }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityLabel(co.name + ", earned " + cur.short(co.sales) + ", cost " + cur.short(co.costs) + ", result " + cur.short(co.profit))
                .accessibilityIdentifier("day-report-company-\(co.id)")
        } else {
            row.accessibilityIdentifier("day-report-company-\(co.id)")
        }
    }

    private var balanceCard: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text("Account balance").mbText(.name, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            MBMoney(amount: r.cashEnd, currency: homeCurrency, role: .cardFigure, kind: .amount, countsUp: counting)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("day-report-balance")
    }
}

struct DayReportCompanyDetail: View {
    let company: DayReportCompany
    let currency: Currency
    var art: MBArtKey? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.m) {
                MBCrestWell(art: art, size: .s78, label: company.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(company.name).mbText(.momentTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    Text(company.units == 1 ? "1 sold" : "\(company.units) sold").mbText(.caption, color: MB.inkSoft)
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Result").mbText(.cardTitle, color: MB.ink)
                MBMoney(amount: company.profit, currency: currency, role: .heroFigure, kind: .change, countsUp: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityElement(children: .combine)
            VStack(spacing: 0) {
                figureRow("Earned", company.sales, .amount)
                MBHairline()
                figureRow("Cost", company.costs, .cost)
                MBHairline()
                figureRow("Cash moved", company.cashChange, .change)
            }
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

    private func art(of co: DayReportCompany) -> MBArtKey? {
        store.engine.map { (e: GameEngine) -> MBArtKey in EmpireArt.company(co.id, in: e) }
    }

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
                        DayReportCompanyDetail(company: co, currency: currency(of: co), art: art(of: co))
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
        .accessibilityAction(named: "Continue") { finish() }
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
        Button("Continue") { finish() }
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
