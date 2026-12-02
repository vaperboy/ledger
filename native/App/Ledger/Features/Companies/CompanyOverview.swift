import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Events
import Simulation

struct CompanyHero: View {
    var label: String
    var value: String
    var tint: Color? = nil
    var change: String = ""
    var changeTint: Color? = nil
    var context: String = ""
    var trend: [Double] = []
    var live: Double? = nil
    var liveFormat: ((Double) -> String)? = nil
    var gain: Double? = nil
    var compareBefore: Double? = nil
    var compareAgainst: String = ""
    var travelID: String? = nil
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 42

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label.tidyText).mbText(.caption, color: MB.inkFaint)
            HStack(alignment: .center, spacing: MB.Space.m) {
                figure
                Spacer(minLength: 0)
                if trend.count >= 2 {
                    MBSparkline(points: trend, tone: changeTint == MB.gain ? .gain : (changeTint == MB.loss ? .loss : .neutral)).frame(width: 88, height: 36).accessibilityHidden(true)
                }
            }
            if compareBefore != nil, let live {
                HStack(spacing: MB.Space.s) {
                    CompanyChangeNote(now: live, before: compareBefore, against: compareAgainst, format: liveFormat ?? { (v: Double) -> String in String(Int(saturating: v)) })
                    if !context.isEmpty { Text(context.tidyText).mbText(.body, color: MB.inkSoft) }
                }
            } else if !change.isEmpty || !context.isEmpty { contextLine }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var figure: some View {
        if let live, let liveFormat {
            HStack(spacing: MB.Space.s) {
                if let gain, abs(gain) >= 0.5 { MBTriangle(up: gain > 0).fill(gain > 0 ? MB.gain : MB.loss).frame(width: size * 0.4, height: size * 0.34).accessibilityHidden(true) }
                MBRollingFigure(value: live, format: liveFormat, delta: true)
                    .mbText(.heroFigure)
                    .mbTravelTarget(id: travelID)
                    .foregroundStyle(tint ?? MB.ink).lineLimit(2).minimumScaleFactor(0.8)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(((gain ?? 0) > 0.5 ? "up " : (gain ?? 0) < -0.5 ? "down " : "") + liveFormat(live))
        } else {
            plainFigure
        }
    }

    @ViewBuilder private var plainFigure: some View {
        let t = Text(value.tidyText).mbText(.heroFigure)
            .foregroundStyle(tint ?? MB.ink).lineLimit(2).minimumScaleFactor(0.8)
        t
    }

    private var contextLine: some View {
        let sep: String = !change.isEmpty && !context.isEmpty ? "  \u{00B7}  " : ""
        return (Text(change.tidyText).foregroundColor(changeTint ?? MB.inkSoft) + Text((sep + context).tidyText).foregroundColor(MB.inkSoft))
            .mbText(.rowFigure, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct PageGroup<Content: View, Trailing: View>: View {
    var title: String
    var spacing: CGFloat = 0
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if !title.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(title.tidyText).mbText(.caption, color: MB.inkFaint)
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
        case money(CompanyMoneyPart)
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

    struct TileSummary: Equatable, Sendable, Identifiable {
        var label: String
        var value: Double?
        var text: String?
        var kind: MBMoney.Kind?
        var sub: String
        var id: String { label }
    }

    var status: CompanyStatus
    var worth: Double
    var verdict: String
    var issues: [IssueSummary]
    var tiles: [TileSummary]
    var series: CompanyChartSeries
    var allClearText: String
    var currencyCode: String

    static let monthNames: [String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    static func make(_ e: GameEngine, companyID: Int) -> CompanyOverviewSummary {
        guard let co = e.state.company(companyID) else {
            return CompanyOverviewSummary(status: .bust, worth: 0, verdict: "", issues: [], tiles: [], series: CompanyChartSeries(), allClearText: "", currencyCode: "")
        }
        let h: CompanyHealth = e.companyHealth(co)
        let ops: OperationsFigures? = e.operationsFigures(companyID: co.id)
        let worth: Double = CompanySale.estimatedValue(e.state, companyID: co.id, data: e.data)
        let history: [MonthRecord] = Array(co.monthlyHistory.suffix(24))
        let labels: [String] = history.map { (r: MonthRecord) -> String in monthNames[(((r.monthIndex - 1) % 12) + 12) % 12] }
        let series = CompanyChartSeries(cash: h.cashSeries, revenue: h.revenueSeries, profit: h.profitSeries, labels: labels)
        let lastMonth: MonthRecord? = co.monthlyHistory.last
        let margin: String = h.marginTTM.map { (m: Double) -> String in String(format: "%.0f%%", m * 100) } ?? "\u{2013}"
        let lasts: String = h.weeksOfCash > 0 ? String(format: "%.0f weeks", h.weeksOfCash) : "\u{2013}"
        let tiles: [TileSummary] = [
            TileSummary(label: "Sales last week", value: co.lastWeekRevenue, text: nil, kind: .amount, sub: ""),
            TileSummary(label: "Profit last month", value: lastMonth?.profit, text: lastMonth == nil ? "\u{2013}" : nil, kind: .change, sub: ""),
            TileSummary(label: "Margin, 12 months", value: nil, text: margin, kind: nil, sub: ""),
            TileSummary(label: "Cash lasts", value: nil, text: lasts, kind: nil, sub: "at current costs"),
        ]
        let tight: Bool = h.label == "Struggling" || h.label == "Tight"
        return CompanyOverviewSummary(
            status: co.status, worth: worth, verdict: verdict(co), issues: issues(e, co, h, ops), tiles: tiles, series: series,
            allClearText: tight ? "Nothing waits for you, but margins are thin." : "Nothing needs you here.",
            currencyCode: e.currency(for: co).country.currencyCode)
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
            out.append(IssueSummary(id: "cash", icon: .warning, tone: .loss, title: "Out of cash", sub: "Bills and wages are at risk: put money in or cut costs", action: "Open finances", target: .money(.summary)))
        }
        if behind { out.append(IssueSummary(id: "behind", icon: .warning, tone: .loss, title: "Behind on payments", sub: "Loans or suppliers", action: "Open finances", target: .money(.summary))) }
        if runner.nobody { out.append(IssueSummary(id: "nobody", icon: .person, tone: .loss, title: runner.title, sub: runner.why, action: "Open Team", target: .tab(.team))) }
        for m in asks.prefix(3) {
            out.append(IssueSummary(id: "ask\(m.id)", icon: .inbox, tone: .caution, title: m.title, sub: m.from.isEmpty ? "Waiting for your answer" : "From \(m.from)", action: "Decide", target: .message(m.id)))
        }
        if setupLeft > 0 { out.append(IssueSummary(id: "setup", icon: .document, tone: .caution, title: "\(setupLeft.countText("thing")) left before opening", sub: "Documents, premises, equipment, stock", action: "Open setup", target: .setup)) }
        if co.status == .closed { out.append(IssueSummary(id: "closed", icon: .settings, tone: .caution, title: "Closed", sub: "Reopen it or close down for good", action: "Open settings", target: .money(.settings))) }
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
                    Text(issue.title.tidyText).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    if !issue.sub.isEmpty { Text(issue.sub.tidyText).mbText(.caption, color: MB.inkSoft).lineLimit(3).fixedSize(horizontal: false, vertical: true) }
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
    var openMoney: (CompanyMoneyPart) -> Void = { _ in }

    var body: some View {
        let co = company
        let s: CompanyOverviewSummary = store.summary("coOverview\(co.id)") { CompanyOverviewSummary.make($0, companyID: co.id) }
            ?? CompanyOverviewSummary.make(engine, companyID: co.id)
        let currency: Currency = engine.currency(for: co)
        let trading: Bool = s.status == .open || s.status == .closed
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            CompanyHero(label: "Worth", value: store.money(s.worth, in: co),
                        context: s.verdict, live: s.worth,
                        liveFormat: { (v: Double) -> String in store.money(v, in: co) },
                        travelID: "figure-company.\(co.id)")
            MBCardGrid(items: items(s, trading: trading)) { (item: MBGridItem) in
                cell(item, s, currency: currency)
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
            out.append(MBGridItem(id: "chart", span: .full, kind: .fit, priority: 1))
            for n in s.tiles.indices {
                out.append(MBGridItem(id: "tile\(n)", span: .half, kind: .half, priority: 2 + n))
            }
        }
        return out
    }

    @ViewBuilder private func cell(_ item: MBGridItem, _ s: CompanyOverviewSummary, currency: Currency) -> some View {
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
        } else if item.id.hasPrefix("tile"), let n = Int(item.id.dropFirst(4)), n < s.tiles.count {
            tile(s.tiles[n], currency: currency)
        }
    }

    private func tile(_ t: CompanyOverviewSummary.TileSummary, currency: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(t.label).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            if let v = t.value, let kind = t.kind {
                MBRollingFigure(value: v, currency: currency, role: .cardFigure, kind: kind, feedback: false)
            } else {
                Text(t.text ?? "").mbText(.cardFigure, color: MB.inkBright).monospacedDigit()
            }
            if !t.sub.isEmpty { Text(t.sub).mbText(.micro, color: MB.inkFaint) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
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
        case .money(let m):
            MBHaptics.play(.select)
            if m == .settings { store.push(.companySettings(company.id)) } else { openMoney(m) }
        case .message(let id): store.openMessage(id)
        case .setup:
            guard CompanyDetailView.availableSections(company, engine).contains(.setup) else { return }
            MBHaptics.play(.select)
            store.openCompany(company.id, section: .setup)
        }
    }
}

private struct CompanyChangeNote: View {
    var now: Double
    var before: Double?
    var against: String
    var format: (Double) -> String

    var body: some View {
        if let before {
            let d: Double = now - before
            if abs(d) < 0.5 {
                Text("level on " + against).mbText(.body, color: MB.inkFaint)
            } else {
                let crossed: Bool = (now < 0) != (before < 0) && abs(before) >= 0.5
                let size: String = crossed ? format(abs(d)) : ReportMath.share(now, before).map { (s: Double) -> String in
                    let p: Double = abs(s) * 100
                    return p < 10 ? String(format: "%.1f%%", p) : String(format: "%.0f%%", p)
                } ?? format(abs(d))
                let words: String = (d > 0 ? "up " : "down ") + size + " on " + against
                let tint: Color = d > 0 ? MB.gain : MB.loss
                HStack(spacing: MB.Space.xxs) {
                    MBTriangle(up: d > 0).fill(tint).frame(width: 8, height: 7)
                    Text(words).mbText(.rowFigure, color: tint).lineLimit(1).minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(words)
            }
        }
    }
}
