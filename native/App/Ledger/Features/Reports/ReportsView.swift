import SwiftUI
import GameCore
import Countries
import Simulation

struct ReportsContent: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbMotion) private var motion
    @State private var kind: ReportKind
    @State private var summary: ReportsSummary?
    @State private var selected: [String: Int] = [:]
    @State private var metric: ReportChartMetric = .profit
    @State private var forward = true
    @State private var lastStep = Date.distantPast

    init(kind: ReportKind = .week) {
        _kind = State(initialValue: kind)
    }

    @available(*, deprecated, message: "Pass a kind instead.")
    init(engine: GameEngine) {
        self.init(kind: .week)
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            MBSegmented(selection: $kind, items: ReportKind.allCases, title: { (k: ReportKind) in k.title }, style: .tabs, label: "Report period")
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.s)
            content
        }
        .mbScreen(title: "Reports")
        .task(id: kind) { load() }
        .task { if case .reports(let k)? = store.appRequest { kind = k } }
        .onChange(of: store.appRequest) { _, r in if case .reports(let k)? = r { kind = k } }
    }

    private func load() {
        let k = kind
        summary = store.summary("reports." + k.rawValue) { (e: GameEngine) -> ReportsSummary in ReportsSummary.make(e, kind: k) }
    }

    @ViewBuilder private var content: some View {
        if let s = summary, s.kind == kind {
            if s.reports.isEmpty {
                MBScroll {
                    MBEmptyState(drawing: .emptyReports, title: "The first report arrives at the end of your first full week.")
                        .accessibilityIdentifier("empty-reports")
                        .frame(maxWidth: .infinity, minHeight: 360)
                        .padding(.top, MB.Space.xxl)
                }
            } else if let cur = store.engine?.homeCurrency {
                page(s, cur)
            }
        } else {
            MBScroll {
                MBSkeletonCard(kind: .hero)
                MBSkeletonCard(kind: .half)
                MBSkeletonCard(kind: .half)
            }
        }
    }

    private var format: ReportFormat {
        ReportFormat(short: { store.short($0) }, money: { store.money($0) })
    }

    private var slide: AnyTransition {
        if motion.reduceMotion { return .opacity }
        let dx: CGFloat = forward ? 12 : -12
        return .asymmetric(insertion: .offset(x: dx).combined(with: .opacity), removal: .offset(x: -dx).combined(with: .opacity))
    }

    private func index(_ s: ReportsSummary) -> Int {
        guard let id = selected[kind.rawValue], let i = s.reports.firstIndex(where: { $0.id == id }) else { return s.reports.count - 1 }
        return i
    }

    private func select(_ i: Int, _ s: ReportsSummary, scrub: Bool) {
        let current = index(s)
        guard i != current, s.reports.indices.contains(i) else { return }
        if scrub {
            if Date().timeIntervalSince(lastStep) >= 0.05 {
                lastStep = Date()
                MBHaptics.play(.step)
            }
        } else {
            MBHaptics.play(.select)
            MBSound.play(.select)
        }
        forward = i > current
        withAnimation(MBMotion.enter) { selected[kind.rawValue] = s.reports[i].id }
    }

    private func page(_ s: ReportsSummary, _ cur: Currency) -> some View {
        let i = index(s)
        let p = s.reports[i]
        return MBScroll {
            header(s, i)
            hero(p, cur).id(p.id).transition(slide)
            if s.reports.count >= 2 { history(s, i) }
            if !p.story.isEmpty { story(p).id(p.id).transition(slide) }
            lines(p, cur).id(p.id).transition(slide)
            more(p, s.kind).id(p.id).transition(slide)
        }
    }

    private func header(_ s: ReportsSummary, _ i: Int) -> some View {
        let p = s.reports[i]
        return HStack(spacing: MB.Space.s) {
            MBRoundButton(icon: .back, label: "Earlier report") { select(i - 1, s, scrub: false) }
                .disabled(i == 0)
            VStack(spacing: MB.Space.xxs) {
                Text(p.title).mbText(.cardTitle, color: MB.ink).lineLimit(1).minimumScaleFactor(0.8)
                Text(p.range).mbText(.caption, color: MB.inkFaint).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentTransition(.opacity)
            MBRoundButton(icon: .chevron, label: "Later report") { select(i + 1, s, scrub: false) }
                .disabled(i >= s.reports.count - 1)
        }
    }

    private func hero(_ p: ReportsSummary.ReportPageSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBHeroFigure(label: "Profit after tax", amount: p.profit, currency: cur,
                         delta: p.previousProfit.map { p.profit - $0 }, deltaCaption: p.previousProfit == nil ? "" : "on last " + kind.noun)
            if p.previousProfit == nil {
                Text("Nothing earlier to compare with.").mbText(.caption, color: MB.inkFaint)
            }
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Net worth").mbText(.caption, color: MB.inkFaint)
                MBMoney(amount: p.netWorth, currency: cur, role: .rowFigure)
                MBPill(text: format.signed(p.netWorthChange) + (p.netWorthShare.map { " " + format.percent($0) } ?? ""),
                       direction: p.netWorthChange > 0.5 ? .up : p.netWorthChange < -0.5 ? .down : .flat)
            }
            if p.partial {
                Text("This period began part-way through: the game was saved before reports existed.")
                    .mbText(.caption, color: MB.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func history(_ s: ReportsSummary, _ i: Int) -> some View {
        let values: [Double] = metric == .profit ? s.history : s.netWorthHistory
        let p = s.reports[i]
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBSegmented(selection: $metric, items: ReportChartMetric.allCases, title: { (m: ReportChartMetric) in m.rawValue }, style: .range, label: "Chart measure")
            MBBarSlots(values: values.map { Optional($0) }, labels: s.labels, currentIndex: i,
                       spoken: metric.rawValue + " over the last \(values.count) " + s.kind.noun + "s. " + p.title + ": " + store.short(values[i]))
                .overlay {
                    GeometryReader { geo in
                        Color.clear
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0).onChanged { drag in
                                    let share = max(0, min(0.999, drag.location.x / max(geo.size.width, 1)))
                                    select(Int(share * Double(values.count)), s, scrub: true)
                                }
                            )
                    }
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func story(_ p: ReportsSummary.ReportPageSummary) -> some View {
        ReportCard(title: "In short") {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                ForEach(Array(p.story.enumerated()), id: \.offset) { n, sentence in
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
                        Circle().fill(MB.brassHi).frame(width: 6, height: 6)
                        Text(sentence).mbText(.body, color: MB.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .mbStagger(n)
                }
            }
        }
    }

    private func lines(_ p: ReportsSummary.ReportPageSummary, _ cur: Currency) -> some View {
        ReportCard(title: "Profit and loss") {
            ForEach(Array(p.lines.enumerated()), id: \.element.id) { n, line in
                if n > 0 { ReportDivider() }
                let change = ReportChangeText(now: line.amount, before: line.previous, isCost: line.key.isCost, format: format)
                NavigationLink {
                    ReportDetailHost(kind: kind, reportID: p.id, dest: .line(line.key))
                } label: {
                    MBRow(title: line.key.title, chevron: true) {
                        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                            MBMoney(amount: line.amount, currency: cur, role: .rowFigure, kind: line.key.id == "net" ? .change : .amount)
                            if !change.text.isEmpty { Text(change.text).mbText(.caption, color: change.tint) }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func more(_ p: ReportsSummary.ReportPageSummary, _ kind: ReportKind) -> some View {
        ReportCard(title: "Behind the figures") {
            ForEach(Array(p.more.enumerated()), id: \.element.id) { n, link in
                if n > 0 { ReportDivider() }
                NavigationLink {
                    ReportDetailHost(kind: kind, reportID: p.id, dest: link.dest)
                } label: {
                    MBRow(title: link.title, subtitle: link.subtitle, chevron: true) { EmptyView() }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

enum ReportDest: Hashable, Sendable {
    case movements, bills, worth, cash, people, tax, companies
    case line(ReportLineKey)

    var title: String {
        switch self {
        case .movements: return ReportPage.movements.rawValue
        case .bills: return ReportPage.bills.rawValue
        case .worth: return "Net worth"
        case .cash: return "Your account"
        case .people: return "Customers and people"
        case .tax: return "Tax and dividends"
        case .companies: return "Companies"
        case .line(let k): return k.title
        }
    }
}

struct ReportDetailHost: View {
    @Environment(GameStore.self) var store
    var kind: ReportKind
    var reportID: Int
    var dest: ReportDest

    var body: some View {
        let all: [PeriodReport] = store.memo("reports." + kind.rawValue) { (g: GameEngine) -> [PeriodReport] in g.reports(kind) } ?? []
        if let e = store.engine, let r = all.first(where: { $0.id == reportID }) {
            page(e, r, all, e.homeCurrency)
        }
    }

    @ViewBuilder private func page(_ e: GameEngine, _ r: PeriodReport, _ all: [PeriodReport], _ cur: Currency) -> some View {
        switch dest {
        case .line(let key):
            ReportLineDetail(report: r, history: all, key: key, currency: cur)
        case .movements:
            ReportMovements(reportID: r.id, kind: kind)
                .mbScreen(title: dest.title, subtitle: r.title)
        case .bills:
            ReportBills(reportID: r.id, kind: kind)
                .mbScreen(title: dest.title, subtitle: r.title)
        case .worth:
            MBScroll { ReportWorthCards(report: r, currency: cur) }
                .mbScreen(title: dest.title, subtitle: r.title)
        case .cash:
            MBScroll { ReportCashCard(report: r, currency: cur) }
                .mbScreen(title: dest.title, subtitle: r.title)
        case .people:
            MBScroll { ReportPeopleCard(report: r, currency: cur) }
                .mbScreen(title: dest.title, subtitle: r.title)
        case .tax:
            MBScroll { ReportTaxCards(engine: e, report: r, currency: cur) }
                .mbScreen(title: dest.title, subtitle: r.title)
        case .companies:
            MBScroll { ReportCompaniesCard(report: r, currency: cur, kind: kind) }
                .mbScreen(title: dest.title, subtitle: r.title)
        }
    }
}

private struct ReportWorthCards: View {
    @Environment(GameStore.self) var store
    var report: PeriodReport
    var currency: Currency

    private func row(_ title: String, _ value: Double, kind: MBMoneyKind = .amount, subtitle: String? = nil) -> some View {
        MBRow(title: title, subtitle: subtitle) { MBMoney(amount: value, currency: currency, role: .rowFigure, kind: kind) }
    }

    var body: some View {
        let a = report.netWorthStart, b = report.netWorthEnd
        ReportCard(title: "Net worth") {
            row("Start", a.total)
            ReportDivider()
            row("End", b.total)
            ReportDivider()
            row("Change", b.total - a.total, kind: .change)
        }
        .mbStagger(0)
        ReportCard(title: "What it is made of") {
            row("Your account", b.cash, subtitle: "Start " + store.short(a.cash))
            ReportDivider()
            row("Investments", b.investments, subtitle: "Start " + store.short(a.investments))
            ReportDivider()
            row("Companies", b.companies, subtitle: "Start " + store.short(a.companies))
            if a.luxury != 0 || b.luxury != 0 {
                ReportDivider()
                row("Luxury items", b.luxury, subtitle: "Start " + store.short(a.luxury))
            }
            ReportDivider()
            row("Debt and tax owed", b.debt, subtitle: "Start " + store.short(a.debt))
        }
        .mbStagger(1)
    }
}

private struct ReportCashCard: View {
    var report: PeriodReport
    var currency: Currency

    var body: some View {
        let g = report.group
        let flows = g.accountFlows.filter { abs($0.amount) >= 0.5 }
        ReportCard(title: "Your account") {
            MBRow(title: "At start") { MBMoney(amount: g.accountStart, currency: currency, role: .rowFigure) }
            ForEach(Array(flows.enumerated()), id: \.element.id) { n, flow in
                ReportDivider()
                MBRow(title: flow.label) { MBMoney(amount: flow.amount, currency: currency, role: .rowFigure, kind: .change) }
                    .mbStagger(n)
            }
            ReportDivider()
            MBRow(title: "At end") { MBMoney(amount: g.accountEnd, currency: currency, role: .rowFigure) }
        }
    }
}

private struct ReportPeopleCard: View {
    var report: PeriodReport
    var currency: Currency

    private func count(_ title: String, _ value: String, tint: Color = MB.inkBright) -> some View {
        MBRow(title: title) { Text(value).mbText(.rowFigure, color: tint) }
    }

    var body: some View {
        let g = report.group
        ReportCard(title: "Customers and people") {
            count("Customers served", NumberStyle.home.grouped(g.customers))
            ReportDivider()
            count("How busy", g.capacityUse.map { NumberStyle.home.percentPoints($0 * 100, decimals: 0) } ?? "–")
            ReportDivider()
            count("Average reputation", Words.move(g.reputationStart, g.reputationEnd, scale: .quality),
                  tint: MB.change(g.reputationEnd - g.reputationStart))
            ReportDivider()
            count("Hired", "\(g.hired)")
            ReportDivider()
            count("Left", "\(g.left)")
            ReportDivider()
            MBRow(title: "Wages") { MBMoney(amount: g.wagesPaid, currency: currency, role: .rowFigure) }
            ReportDivider()
            count("Decisions answered", "\(g.decisionsAnswered)")
            if g.breakdowns + g.complaints + g.fineCount > 0 {
                ReportDivider()
                count("Breakdowns", "\(g.breakdowns)", tint: MB.caution)
                ReportDivider()
                count("Complaints", "\(g.complaints)", tint: MB.caution)
                ReportDivider()
                count("Fines", "\(g.fineCount)", tint: MB.caution)
            }
        }
    }
}

private struct ReportTaxCards: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var report: PeriodReport
    var currency: Currency

    var body: some View {
        let g = report.group
        let year = engine.yearInProgress
        ReportCard(title: "Tax and dividends") {
            MBRow(title: "Tax paid in cash") { MBMoney(amount: g.taxPaid, currency: currency, role: .rowFigure) }
            ReportDivider()
            MBRow(title: "Corporate tax charged") { MBMoney(amount: g.pnl.tax, currency: currency, role: .rowFigure) }
            ReportDivider()
            MBRow(title: "Dividends received") { MBMoney(amount: g.dividendsReceived, currency: currency, role: .rowFigure) }
            ReportDivider()
            MBRow(title: "Personal income tax settled") { MBMoney(amount: g.personalTax, currency: currency, role: .rowFigure) }
            ReportDivider()
            MBRow(title: "Income tax estimate, \(year.year) so far") { MBMoney(amount: year.personalTaxEstimate, currency: currency, role: .rowFigure) }
            ReportDivider()
            MBRow(title: "Income tax already withheld") { MBMoney(amount: year.taxWithheld, currency: currency, role: .rowFigure) }
            ReportDivider()
            MBRow(title: "Wealth change", subtitle: report.netWorthShare.map { ReportFormat(short: { store.short($0) }, money: { store.money($0) }).percent($0) }) {
                MBMoney(amount: report.netWorthChange, currency: currency, role: .rowFigure, kind: .change)
            }
        }
        .mbStagger(0)
        YearTaxBlock()
    }
}

private struct ReportCompaniesCard: View {
    @Environment(GameStore.self) var store
    var report: PeriodReport
    var currency: Currency
    var kind: ReportKind

    var body: some View {
        let order = report.ranking + report.companies.map { $0.id }.filter { !report.ranking.contains($0) }
        let rows = order.compactMap { report.company($0) }
        let format = ReportFormat(short: { store.short($0) }, money: { store.money($0) })
        ReportCard(title: kind == .year ? "Ranking" : "Companies") {
            if rows.isEmpty {
                Text("No company has figures for this period.").mbText(.caption, color: MB.inkFaint)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { n, c in
                if n > 0 { ReportDivider() }
                let before = report.previous?.companies.first(where: { $0.id == c.id })?.pnl.netProfit
                let change = ReportChangeText(now: c.pnl.netProfit, before: before, isCost: false, format: format)
                let margin = c.margin.map { " · margin " + NumberStyle.home.percentPoints($0 * 100, decimals: 0) } ?? ""
                MBRow(title: (kind == .year ? "\(n + 1). " : "") + c.name, subtitle: "Revenue " + store.short(c.pnl.revenue) + margin) {
                    HStack(spacing: MB.Space.s) {
                        if c.id == report.bestCompanyID { MBStatusPill(text: "Best", state: .ok) }
                        if c.id == report.worstCompanyID { MBStatusPill(text: "Weakest", state: .bad) }
                        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                            MBMoney(amount: c.pnl.netProfit, currency: currency, role: .rowFigure, kind: .change)
                            if !change.text.isEmpty { Text(change.text).mbText(.caption, color: change.tint) }
                        }
                    }
                }
                .mbStagger(n)
            }
        }
    }
}
