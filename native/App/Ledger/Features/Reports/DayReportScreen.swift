import SwiftUI
import Countries
import GameCore
import Simulation

struct DayReportSummary: Equatable, Sendable, Identifiable {
    var id: String
    var report: DayReport

    static func make(_ r: DayResult) -> DayReportSummary {
        DayReportSummary(id: GameStore.saveID(r.engine.state) + ".\(r.engine.state.week).\(r.engine.state.day)", report: r.report)
    }
}

struct DayReportOpenRows: Equatable, Sendable {
    private(set) var open: Set<String> = []

    func isOpen(_ id: String) -> Bool { open.contains(id) }

    mutating func toggle(_ id: String) {
        if open.contains(id) { open.remove(id) } else { open.insert(id) }
    }
}

struct DayReportTable: View {
    let summary: DayReportSummary
    let homeCurrency: Currency
    var counting = true
    var companyCurrency: (Int) -> Currency
    @State private var rows = DayReportOpenRows()
    @State private var totalPulse = false

    private var r: DayReport { summary.report }

    private var businessCount: String {
        r.companies.count == 1 ? "1 business" : "\(r.companies.count) businesses"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            head
            if !r.lines.isEmpty { linesCard }
            if r.lines.contains(where: { !$0.countsInResult }) { setAsideCard }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-table")
        .task {
            guard counting else { return }
            await MBMotion.sleep(0.9)
            totalPulse.toggle()
        }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("DAY REPORT \u{00B7} " + r.weekdayDate.uppercased()).mbText(.overline, color: MB.inkSoft)
                .accessibilityAddTraits(.isHeader)
            MBMoney(amount: r.profit, currency: homeCurrency, role: .displayFigure, kind: .change, countsUp: counting)
                .mbSuccessPulse(totalPulse)
                .accessibilityIdentifier("day-report-total")
            HStack(spacing: MB.Space.s) {
                Text("Cash after").mbText(.caption, color: MB.inkSoft)
                MBMoney(amount: r.cashEnd, currency: homeCurrency, role: .rowFigure, kind: .amount, countsUp: counting)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day-report-balance")
            Text(businessCount + " \u{00B7} tap a line to see where it came from").mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var linesCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(r.resultLines.enumerated()), id: \.element.id) { (n: Int, line: DayReportLine) in
                lineRow(line).mbStagger(n)
                MBHairline()
            }
            HStack(spacing: MB.Space.s) {
                Text("Day result").mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBMoney(amount: r.profit, currency: homeCurrency, role: .rowFigure, kind: .change)
            }
            .frame(minHeight: MB.Space.row)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day-report-result")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private var setAsideCard: some View {
        VStack(spacing: 0) {
            ForEach(r.lines.filter { !$0.countsInResult }, id: \.id) { (line: DayReportLine) in
                lineRow(line)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func lineRow(_ line: DayReportLine) -> some View {
        let isOpen: Bool = rows.isOpen(line.id)
        return VStack(spacing: 0) {
            Button {
                MBHaptics.play(.tick)
                withAnimation(MBMotion.fade) { rows.toggle(line.id) }
            } label: {
                HStack(spacing: MB.Space.s) {
                    Text(line.label).mbText(.name, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: line.amount, currency: homeCurrency, role: .rowFigure, kind: line.countsInResult ? .change : .cost)
                    MBIconView(.chevron, size: 14, color: MB.inkFaint).rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .frame(minHeight: MB.Space.row)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityValue(isOpen ? "Open" : "Closed")
            .accessibilityHint("Shows where it came from")
            .accessibilityIdentifier("day-report-line-\(line.id)")
            if isOpen { detail(line) }
        }
    }

    private func detail(_ line: DayReportLine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            ForEach(line.businesses, id: \.id) { (business: DayReportBusinessLine) in
                businessBlock(business)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, MB.Space.m)
        .transition(.opacity)
        .accessibilityIdentifier("day-report-detail-\(line.id)")
    }

    private func businessBlock(_ business: DayReportBusinessLine) -> some View {
        let cur: Currency = companyCurrency(business.id)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.s) {
                Text(business.name).mbText(.body, color: MB.ink).lineLimit(2)
                Spacer(minLength: MB.Space.s)
                MBMoney(amount: abs(business.amount), currency: cur, role: .rowFigure, kind: .cost)
            }
            ForEach(business.items, id: \.id) { (item: DayReportItem) in
                HStack(spacing: MB.Space.s) {
                    Text(itemLabel(item, currency: cur)).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: abs(item.amount), currency: cur, role: .smallFigure, kind: .cost)
                }
                .padding(.leading, MB.Space.m)
            }
            if let reason = business.reason {
                Text(reason).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, MB.Space.m)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func itemLabel(_ item: DayReportItem, currency: Currency) -> String {
        guard item.quantity > 1 else { return item.label }
        return "\(item.quantity) \u{00D7} \(item.label) at \(currency.unitPrice(abs(item.amount) / Double(item.quantity)))"
    }
}

struct DayReportStage: View {
    let summary: DayReportSummary
    var onFinish: () -> Void

    @Environment(GameStore.self) private var store
    @State private var finished = false

    private var home: Currency { store.engine?.homeCurrency ?? MBSample.currency }

    private func currency(ofCompany id: Int) -> Currency {
        guard let e = store.engine, let c = e.state.company(id) else { return home }
        return e.currency(for: c)
    }

    var body: some View {
        ZStack {
            Rectangle().fill(MBInk(MB.groundDeep)).ignoresSafeArea()
            ScrollView {
                DayReportTable(summary: summary, homeCurrency: home, companyCurrency: currency(ofCompany:))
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
        .accessibilityAction(named: "Continue") { finish() }
    }

    private var foot: some View {
        Button("Continue") { finish() }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("report-continue")
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: .infinity)
            .background { Rectangle().fill(MBInk(MB.groundDeep)).ignoresSafeArea() }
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
                            .mbPlayerStyle(PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID()))
                            .id(s.id)
                            .opacity(leaving ? 0 : 1)
                            .transition(.opacity)
                            .task(id: s.id) {
                                leaving = false
                                MBHaptics.play(.figureLand)
                            }
                    }
                }
                .animation(MBMotion.reveal, value: current?.id)
                .animation(MBMotion.reveal, value: leaving)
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
