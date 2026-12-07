import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Events
import Simulation

struct PageGroup<Content: View, Trailing: View>: View {
    var title: String
    var spacing: CGFloat = 0
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if !title.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).mbText(.caption, color: MB.inkFaint)
                    Spacer(minLength: MB.Space.s)
                    trailing()
                }
            }
            VStack(alignment: .leading, spacing: spacing) { content() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension PageGroup where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

enum CompanyRunner {
    struct Reading { var short: String; var line: String; var nobody: Bool; var title: String; var why: String }

    static func of(_ co: Company, _ e: GameEngine) -> Reading {
        if let boss = e.decisionChain(companyID: co.id).first {
            let role: String = GameEngine.bossTitle(boss.kind, trade: e.tradeInfo(companyID: co.id)).lowercased()
            return Reading(short: "Run by \(boss.name), \(role)", line: "Run by \(boss.name)", nobody: false, title: "", why: "")
        }
        if co.status != .open { return Reading(short: "", line: "", nobody: false, title: "", why: "") }
        if let mid = co.managerID {
            let name: String = e.state.people[mid]?.name ?? "its manager"
            return Reading(short: "Run by \(name)", line: "Run by \(name)", nobody: false, title: "", why: "")
        }
        if OwnerHours.crewRuns(co) { return Reading(short: "Run by its team", line: "The team covers the work", nobody: false, title: "", why: "") }
        if OwnerHours.works(co) && co.ownerHours > 0 {
            return Reading(short: "Run by you", line: "You work here, \(Int(saturating: co.ownerHours.rounded())) h a week", nobody: false, title: "", why: "")
        }
        if OwnerHours.works(co) {
            return Reading(short: "No one runs it", line: "You work here, but with no hours left for it", nobody: true,
                           title: "No one runs it", why: "Your week is full in your other companies and there is no manager")
        }
        return Reading(short: "No one runs it", line: "No manager, and you do not work here", nobody: true,
                       title: "No one runs it", why: "You do not work here and there is no manager")
    }
}

struct CompanyOverviewSummary: ScreenSummary {
    enum Tone: Equatable, Sendable { case loss, caution }

    enum Target: Equatable, Sendable {
        case ops(OpsPart)
        case tab(CompanyTab)
        case page(OverviewPage)
        case finances
        case settings
        case message(Int)
        case setup
    }

    struct IssueSummary: Equatable, Sendable, Identifiable {
        var id: String
        var icon: MBIcon
        var tone: Tone
        var title: String
        var sub: String
        var action: String
        var target: Target
    }

    struct Takings: Equatable, Sendable {
        var daily = false
        var today = 0.0
        var yesterday = 0.0
        var unitsToday = 0.0
        var lastWeek = 0.0
        var profitToday = 0.0
        var worth = 0.0
        var cash = 0.0
        var runway: String?
    }

    var status: CompanyStatus
    var verdict: String
    var issues: [IssueSummary]
    var takings: Takings
    var series: CompanyChartSeries
    var allClearText: String

    static let monthNames: [String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    static func make(_ e: GameEngine, companyID: Int) -> CompanyOverviewSummary {
        guard let co = e.state.company(companyID) else {
            return CompanyOverviewSummary(status: .bust, verdict: "", issues: [], takings: Takings(), series: CompanyChartSeries(), allClearText: "")
        }
        let h: CompanyHealth = e.companyHealth(co)
        let ops: OperationsFigures? = e.operationsFigures(companyID: co.id)
        let history: [MonthRecord] = Array(co.monthlyHistory.suffix(24))
        let labels: [String] = history.map { (r: MonthRecord) -> String in monthNames[(((r.monthIndex - 1) % 12) + 12) % 12] }
        let series = CompanyChartSeries(cash: h.cashSeries, revenue: h.revenueSeries, profit: h.profitSeries, labels: labels)
        let tight: Bool = h.label == "Struggling" || h.label == "Tight"
        return CompanyOverviewSummary(
            status: co.status, verdict: verdict(co), issues: issues(e, co, h, ops), takings: takings(e, co, h), series: series,
            allClearText: tight ? "Nothing waits for you, but margins are thin." : "Nothing needs you here.")
    }

    private static func takings(_ e: GameEngine, _ co: Company, _ h: CompanyHealth) -> Takings {
        let week: Int = e.state.week
        let day: Int = e.state.day
        let today: JSONValue = DailyTrade.soldOn(co, week: week, day: day)
        let before: JSONValue = day > 0 ? DailyTrade.soldOn(co, week: week, day: day - 1) : DailyTrade.soldOn(co, week: week - 1, day: 6)
        var t = Takings()
        t.daily = !today.isNull
        t.today = today["r"].double
        t.yesterday = before["r"].double
        t.unitsToday = today["u"].double
        t.lastWeek = co.lastWeekRevenue
        t.profitToday = DayAccrual.profitToday(co)
        t.worth = CompanySale.estimatedValue(e.state, companyID: co.id, data: e.data)
        t.cash = co.cash
        t.runway = h.cashLastsWeeks.map { (w: Int) -> String in CompanyFigures.runwayText(weeks: Double(w)) }
        return t
    }

    private static func verdict(_ co: Company) -> String {
        switch co.status {
        case .setup: return "Not open yet: finish the setup to start trading"
        case .closed: return "Closed for now: rent and part of the wages still run"
        case .sold: return "No longer yours"
        case .bust: return "Bankrupt"
        default: return "What you could sell it for"
        }
    }

    private static func issues(_ e: GameEngine, _ co: Company, _ h: CompanyHealth, _ ops: OperationsFigures?) -> [IssueSummary] {
        var out: [IssueSummary] = []
        let lastWeek: OperationsFigures.Week? = ops?.weeks.last
        if co.status == .open, let w = lastWeek, w.capacity <= 0, w.demand > 0 {
            let label: String = h.bottleneck ?? ""
            let machine: Bool = label.localizedCaseInsensitiveContains("repair") || label.localizedCaseInsensitiveContains("broken")
            let limit: String = label.isEmpty ? "Staff or equipment is missing: nothing comes in"
                : machine ? "\(label) stopped the work" : "No \(label.lowercased()) to serve them: hire one or work the role yourself"
            let target: Target = machine ? .ops(.equipment) : (label.isEmpty ? .page(.run) : .tab(.team))
            out.append(IssueSummary(id: "nocap", icon: machine ? .wrench : .warning, tone: .loss, title: "Served no one last week",
                                    sub: "\(Int(saturating: w.demand.rounded())) customers wanted to buy. " + limit,
                                    action: machine ? "Open Equipment" : (label.isEmpty ? "Open Manage" : "Open Team"), target: target))
        }
        let asks = e.state.inbox.filter { $0.companyID == co.id && $0.status == "open" }.sorted { $0.week > $1.week }
        let people = co.staff.filter { !$0.value("flag").isNull || $0.noticeWeeks > 0 || $0.sickUntilWeek != nil }.count
        let matters = e.teamOverview().issues.filter { $0.companyID == co.id && $0.needsOwner && [.tired, .managerLeaving, .managerWeak].contains($0.kind) }
        let runner: CompanyRunner.Reading = CompanyRunner.of(co, e)
        let setupLeft = co.status == .setup ? e.openingChecklist(companyID: co.id).filter { !$0.isDone }.count : 0
        let behind = e.state.loans.contains { $0.companyID == co.id && $0.int("miss") > 0 } || co.int("supCut") > 0 || co.int("loanCall") != 0
        if co.cash < 0 && co.status == .open {
            out.append(IssueSummary(id: "cash", icon: .warning, tone: .loss, title: "Out of cash", sub: "Bills and wages are at risk: put money in or cut costs", action: "Open finances", target: .finances))
        }
        if behind { out.append(IssueSummary(id: "behind", icon: .warning, tone: .loss, title: "Behind on payments", sub: "Loans or suppliers", action: "Open finances", target: .finances)) }
        if runner.nobody { out.append(IssueSummary(id: "nobody", icon: .person, tone: .loss, title: runner.title, sub: runner.why, action: "Open Team", target: .tab(.team))) }
        for m in asks.prefix(3) {
            out.append(IssueSummary(id: "ask\(m.id)", icon: .inbox, tone: .caution, title: m.title, sub: m.from.isEmpty ? "Waiting for your answer" : "From \(m.from)", action: "Decide", target: .message(m.id)))
        }
        if setupLeft > 0 { out.append(IssueSummary(id: "setup", icon: .document, tone: .caution, title: "\(setupLeft.countText("thing")) left before opening", sub: "Documents, premises, equipment, stock", action: "Open setup", target: .setup)) }
        if co.status == .closed { out.append(IssueSummary(id: "closed", icon: .settings, tone: .caution, title: "Closed", sub: "Reopen it or close down for good", action: "Open settings", target: .settings)) }
        if !matters.isEmpty {
            let one: Bool = matters.count == 1
            out.append(IssueSummary(id: "matters", icon: .person, tone: .caution, title: one ? matters[0].title : "\(matters.count) staff matters need you", sub: one ? matters[0].detail : "Tired staff or your manager", action: "Open Team", target: .tab(.team)))
        }
        if people > 0 { out.append(IssueSummary(id: "people", icon: .team, tone: .caution, title: "\(people) \(people == 1 ? "person needs" : "people need") attention", sub: "Problems, notice or sickness", action: "Open Team", target: .tab(.team))) }
        return out
    }
}

private struct CompanyFixFirst: View {
    var issues: [CompanyOverviewSummary.IssueSummary]
    var run: (CompanyOverviewSummary.Target) -> Void
    @State private var showAll = false

    private func color(_ t: CompanyOverviewSummary.Tone) -> Color { t == .loss ? MB.loss : MB.caution }

    var body: some View {
        if let first = issues.first {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                head(first)
                    .id(first.id)
                    .transition(.mbCard)
                if issues.count > 1 {
                    Button {
                        MBHaptics.play(.select)
                        withAnimation(MBMotion.enter) { showAll.toggle() }
                    } label: {
                        Text(showAll ? "Hide the rest" : "\(issues.count - 1) more \(issues.count == 2 ? "needs" : "need") you")
                    }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("company-needs-more")
                    if showAll {
                        VStack(spacing: 0) {
                            ForEach(Array(issues.dropFirst().enumerated()), id: \.element.id) { (n: Int, i: CompanyOverviewSummary.IssueSummary) in
                                Button { run(i.target) } label: {
                                    MBRow(title: i.title, subtitle: i.sub) {
                                        MBIconView(i.icon, size: MB.Icon.s, color: color(i.tone)).frame(width: 36, height: 36).mbWell()
                                    } trailing: {
                                        Text(i.action).mbText(.caption, color: MB.brass)
                                    }
                                }
                                .buttonStyle(.plain)
                                .mbStagger(n)
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }
            .animation(MBMotion.enter, value: first.id)
            .mbCard()
            .overlay(alignment: .leading) {
                Capsule().fill(color(first.tone)).frame(width: 2).padding(.vertical, MB.Space.l)
            }
        }
    }

    private func head(_ issue: CompanyOverviewSummary.IssueSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                MBIconView(issue.icon, size: MB.Icon.m, color: color(issue.tone)).frame(width: 44, height: 44).mbWell()
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(issue.title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    if !issue.sub.isEmpty { Text(issue.sub).mbText(.caption, color: MB.inkSoft).lineLimit(3).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
            }
            Button { MBHaptics.play(.tick); run(issue.target) } label: { Text(issue.action) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("company-fix-first")
        }
    }
}

struct CompanyOverview: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var openPage: (OverviewPage) -> Void = { _ in }
    var openTab: (CompanyTab) -> Void = { _ in }
    var openOps: (OpsPart) -> Void = { _ in }
    var openFinances: () -> Void = {}

    var body: some View {
        let co = company
        let s: CompanyOverviewSummary = store.summary("coOverview\(co.id)") { CompanyOverviewSummary.make($0, companyID: co.id) }
            ?? CompanyOverviewSummary.make(engine, companyID: co.id)
        let trading: Bool = s.status == .open || s.status == .closed
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if trading { CompanyTakingsHeadline(takings: s.takings, currency: engine.currency(for: co)) }
            MBCardGrid(items: items(s, trading: trading)) { (item: MBGridItem) in
                cell(item, s)
            }
        }
        .onChange(of: s.issues.first?.id) { (old: String?, new: String?) in
            if old != nil && new == nil && s.status == .open { MBHaptics.play(.outcomeGood) }
        }
    }

    private func items(_ s: CompanyOverviewSummary, trading: Bool) -> [MBGridItem] {
        var out: [MBGridItem] = []
        if s.status == .sold || s.status == .bust {
            out.append(MBGridItem(id: "verdict", span: .full, kind: .strip, priority: 0))
            return out
        }
        if !s.issues.isEmpty {
            out.append(MBGridItem(id: "fix", span: .full, kind: .fit, priority: 0))
        } else if s.status == .open {
            out.append(MBGridItem(id: "clear", span: .full, kind: .strip, priority: 0))
        }
        if trading {
            if s.series.hasHistory { out.append(MBGridItem(id: "chart", span: .full, kind: .fit, priority: 1)) }
        }
        if s.status == .open { out.append(MBGridItem(id: "complaints", span: .full, kind: .fit, priority: 10)) }
        return out
    }

    @ViewBuilder private func cell(_ item: MBGridItem, _ s: CompanyOverviewSummary) -> some View {
        if item.id == "fix" {
            CompanyFixFirst(issues: s.issues, run: run)
        } else if item.id == "clear" {
            HStack(spacing: MB.Space.s) {
                MBIconView(.check, size: MB.Icon.m, color: MB.gain)
                Text(s.allClearText).mbText(.body, color: MB.inkSoft)
                Spacer(minLength: 0)
            }
            .mbCard()
            .accessibilityIdentifier("company-all-clear")
        } else if item.id == "verdict" {
            HStack {
                Text(s.verdict).mbText(.name, color: MB.inkSoft)
                Spacer(minLength: 0)
            }
            .mbCard()
        } else if item.id == "chart" {
            CompanyMainChart(series: s.series, format: { (v: Double) -> String in store.money(v, in: company) })
        } else if item.id == "complaints" {
            CompanyComplaints(engine: engine, company: company)
        }
    }

    private func run(_ target: CompanyOverviewSummary.Target) {
        switch target {
        case .ops(let p): openOps(p)
        case .tab(let t):
            guard CompanyDetailView.availableSections(company, engine).contains(.staff) else { return }
            MBHaptics.play(.select)
            openTab(t)
        case .page(let p):
            guard CompanyDetailView.availableSections(company, engine).contains(.operations) else { return }
            MBHaptics.play(.select)
            openPage(p)
        case .finances:
            MBHaptics.play(.select)
            openFinances()
        case .settings:
            MBHaptics.play(.select)
            store.push(.companySettings(company.id))
        case .message(let id): store.openMessage(id)
        case .setup:
            guard CompanyDetailView.availableSections(company, engine).contains(.setup) else { return }
            MBHaptics.play(.select)
            store.openCompany(company.id, section: .setup)
        }
    }
}

private struct CompanyTakingsHeadline: View {
    let takings: CompanyOverviewSummary.Takings
    let currency: Currency

    var body: some View {
        let t: CompanyOverviewSummary.Takings = takings
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if t.daily {
                MBHeadline(label: "Made today", amount: t.today, currency: currency,
                           change: .against(t.today - t.yesterday, { (v: Double) -> String in currency.short(v) }, since: "yesterday"))
            } else {
                MBHeadline(label: "Made last week", amount: t.lastWeek, currency: currency)
            }
            MBFigureList(rows: rows(t), more: more(t), identifier: "company-figures")
        }
        .accessibilityIdentifier("company-headline")
    }

    private func rows(_ t: CompanyOverviewSummary.Takings) -> [MBFigureItem] {
        var out: [MBFigureItem] = [MBFigureItem(label: "What you could sell it for", value: currency.short(t.worth)),
                                   MBFigureItem(label: "Cash in the company", value: currency.short(t.cash), tint: t.cash < 0 ? MB.loss : MB.ink)]
        if let runway = t.runway { out.append(MBFigureItem(label: "Cash lasts", value: runway)) }
        return out
    }

    private func more(_ t: CompanyOverviewSummary.Takings) -> [MBFigureItem] {
        var out: [MBFigureItem] = []
        if t.daily {
            out.append(MBFigureItem(label: "Sold today", value: Int(saturating: t.unitsToday.rounded()).formatted()))
            out.append(MBFigureItem(label: "Made yesterday", value: currency.short(t.yesterday)))
        }
        out.append(MBFigureItem(label: "Sales last week", value: currency.short(t.lastWeek)))
        out.append(MBFigureItem(label: "Profit today", value: currency.short(t.profitToday, signed: true), tint: MB.change(t.profitToday)))
        return out
    }
}
