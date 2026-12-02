import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

typealias ProjectRows = [(co: Company, board: ProjectBoard)]

func shortDate(week: Int) -> String {
    GameCalendar.dateString(week: week).split(separator: " ").dropLast().joined(separator: " ")
}

struct ActiveVenture: Identifiable, Equatable, Sendable {
    enum Kind: Sendable { case job, event, build }
    struct Figure: Equatable, Sendable { var label: String; var value: String }

    var id: String
    var kind: Kind
    var title: String
    var companyID: Int
    var line: String
    var status: String
    var state: MBStatusPill.State
    var step: String
    var weeksLeft: Int?
    var dueWeek: Int?
    var late: Bool
    var figures: [Figure]
    var lineID: String?
    var stagesTotal: Int
    var stagesDone: Int

    var icon: MBIcon {
        switch kind {
        case .job: return .projects
        case .event: return .calendar
        case .build: return .home
        }
    }

    var kindWord: String {
        switch kind {
        case .job: return "Job"
        case .event: return "Event"
        case .build: return "Construction"
        }
    }

    var timeLeft: String {
        guard let w = weeksLeft else { return "No date set" }
        switch kind {
        case .build: return w <= 0 ? "Stage ends this week" : "Stage ends in " + w.weeksText
        case .event: return w <= 0 ? "Event this week" : "Event in " + w.weeksText
        default: return w <= 0 ? "Due now" : w.weeksText + " left"
        }
    }
}

struct ActiveSummary: ScreenSummary {
    var items: [ActiveVenture]
}

struct BidsSummary: ScreenSummary {
    var open: [TenderBid]
    var sent: [TenderBid]
    var blocked: Int
}

@MainActor enum ProjectBoardRows {
    static func active(_ e: GameEngine) -> [ActiveVenture] {
        let now: Int = e.state.week
        var out: [ActiveVenture] = []
        for l in e.projectTimelines() where l.kind == .job || l.kind == .event || l.kind == .development {
            guard let co = e.state.company(l.companyID) else { continue }
            out.append(fromLine(l, co, now, e))
        }
        return out.sorted { (a: ActiveVenture, b: ActiveVenture) -> Bool in
            if a.late != b.late { return a.late }
            if a.dueWeek != b.dueWeek { return (a.dueWeek ?? Int.max) < (b.dueWeek ?? Int.max) }
            return a.title < b.title
        }
    }

    static func bids(_ e: GameEngine) -> BidsSummary {
        var open: [TenderBid] = []
        var sent: [TenderBid] = []
        var blocked = 0
        for co in e.state.companies where co.status.isLive {
            guard let board = e.projectBoard(companyID: co.id) else { continue }
            open += board.tenders.filter { $0.qualifies && $0.myBid == nil }.map { TenderBid.job($0, company: co, engine: e) }
            sent += board.myTenders.filter { $0.outcome == nil }.map { TenderBid.job($0, company: co, engine: e) }
            blocked += board.tenders.filter { !$0.qualifies && $0.myBid == nil }.count
        }
        return BidsSummary(open: open.sorted { $0.weeksToBid < $1.weeksToBid }, sent: sent, blocked: blocked)
    }

    private static func lineStatus(_ l: ProjectTimeline) -> (String, MBStatusPill.State) {
        if l.overdueWeeks > 0 { return ("Late \(l.overdueWeeks) wk", l.overdueWeeks >= 2 ? .bad : .tight) }
        if l.delayed { return ("Held up", .tight) }
        if (l.progress ?? 0) <= 0 && !l.stages.contains(where: { (s: ProjectTimeline.Stage) -> Bool in s.state == .done && s.name != "Taken on" && s.name != "Booked" }) {
            return (l.kind == .development ? "Planning" : "Waiting", .closed)
        }
        return ("On track", .ok)
    }

    private static func fromLine(_ l: ProjectTimeline, _ co: Company, _ now: Int, _ e: GameEngine) -> ActiveVenture {
        let currency = e.currency(for: co)
        let short: (Double) -> String = { (v: Double) -> String in currency.short(v).tidyMoney }
        let done: Int = l.stages.filter { (s: ProjectTimeline.Stage) -> Bool in s.state == .done }.count
        let current: ProjectTimeline.Stage? = l.stages.first { (s: ProjectTimeline.Stage) -> Bool in s.state == .current }
        let step: String = current.map { (s: ProjectTimeline.Stage) -> String in "Next: " + s.name.lowercased() } ?? (done == l.stages.count ? "Complete" : "")
        let (word, state): (String, MBStatusPill.State) = lineStatus(l)
        let cost: ActiveVenture.Figure = l.costSoFar.map { (c: Double) -> ActiveVenture.Figure in .init(label: "Costs so far", value: short(c)) }
            ?? l.receivedSoFar.map { (r: Double) -> ActiveVenture.Figure in .init(label: "Paid so far", value: short(r)) } ?? .init(label: "Costs so far", value: "None yet")
        let dueText: String = l.dueWeek.map { (w: Int) -> String in shortDate(week: w) } ?? "None set"
        let figures: [ActiveVenture.Figure] = [.init(label: l.kind == .development ? "Expected sales" : "Value", value: short(l.value)), cost,
                                               .init(label: "Next date", value: dueText)]
        let kind: ActiveVenture.Kind = l.kind == .development ? .build : (l.kind == .event ? .event : .job)
        return ActiveVenture(id: l.id, kind: kind, title: l.title.tidyMoney, companyID: co.id, line: "\(co.name) · \(l.subtitle)", status: word, state: state,
                             step: step, weeksLeft: l.dueWeek.map { (w: Int) -> Int in max(0, w - now) }, dueWeek: l.dueWeek,
                             late: l.delayed || l.overdueWeeks > 0, figures: figures, lineID: l.id,
                             stagesTotal: l.stages.count, stagesDone: done)
    }
}

struct ActiveVentureCard: View {
    var venture: ActiveVenture

    var body: some View {
        let v: ActiveVenture = venture
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                MBIconView(v.icon, size: MB.Icon.m, color: v.late ? MB.caution : MB.brass)
                    .frame(width: 36, height: 36)
                    .mbWell(radius: 18)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(v.title).mbText(.name).lineLimit(2).multilineTextAlignment(.leading)
                    Text(v.kindWord + " · " + v.line).mbText(.caption).lineLimit(1)
                }
                Spacer(minLength: MB.Space.s)
                MBStatusPill(text: v.status, state: v.state)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                MBTermCapsules(total: max(1, v.stagesTotal), done: v.stagesDone)
                HStack {
                    Text(v.step).mbText(.caption)
                    Spacer(minLength: MB.Space.s)
                    Text(v.timeLeft).mbText(.caption)
                }
            }
            HStack(alignment: .top, spacing: MB.Space.s) {
                ForEach(v.figures, id: \.label) { (f: ActiveVenture.Figure) in
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(f.label).mbText(.caption).lineLimit(1).minimumScaleFactor(0.8)
                        Text(f.value).mbText(.name).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .padding(MB.Space.s)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mbWell()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct ProjectsActiveSection: View {
    var active: [ActiveVenture]
    var hasCompanies: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Active").mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                if !active.isEmpty { Text("\(active.count) running").mbText(.caption) }
            }
            if active.isEmpty {
                MBEmptyState(drawing: .emptyProjects,
                             title: hasCompanies
                                 ? "Nothing is running. Project companies take jobs as requests come in, and win more through tenders under Bids."
                                 : "No company yet. Open a company first. Its jobs, builds and developments show here with progress and time left.",
                             action: nil)
            }
            ForEach(active) { (v: ActiveVenture) in
                if let line = v.lineID {
                    NavigationLink { ProjectTimelineDetail(lineID: line) } label: { ActiveVentureCard(venture: v) }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("project-active-\(line)")
                }
            }
        }
    }
}

struct ProjectsBidsTab: View {
    @Environment(GameStore.self) var store
    var hasCompanies: Bool

    var body: some View {
        let bids = store.summary("group.projectBids") { (e: GameEngine) -> BidsSummary in ProjectBoardRows.bids(e) } ?? BidsSummary(open: [], sent: [], blocked: 0)
        let closing = bids.open.filter { $0.weeksToBid <= 0 }.count
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Open tenders · \(bids.open.count)").mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                if closing > 0 { Text("\(closing) close this week").mbText(.caption, color: MB.caution) }
            }
            if bids.open.isEmpty {
                MBEmptyState(drawing: .emptyProjects,
                             title: hasCompanies
                                 ? "No open tender for you. New tenders are posted through the weeks. More staff and equipment let you qualify for more."
                                 : "No project companies yet. Builders and agencies bid on tenders from here.",
                             action: nil)
            }
            ForEach(bids.open) { (b: TenderBid) in tenderEntry(b) }
            if bids.blocked > 0 {
                Text("\(bids.blocked) more \(bids.blocked == 1 ? "tender needs" : "tenders need") requirements your firms do not meet yet.").mbText(.caption)
            }
            if !bids.sent.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text("Your bids · \(bids.sent.count)").mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    Text("waiting for a decision").mbText(.caption)
                }
                .padding(.top, MB.Space.s)
                ForEach(bids.sent) { (b: TenderBid) in tenderEntry(b) }
            }
        }
    }

    private func tenderEntry(_ b: TenderBid) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            TenderCard(bid: b) { store.push(.tenderTalk(b)) }
            NavigationLink { ProjectTimelineDetail(lineID: "t\(b.companyID)-\(b.tenderID)") } label: { Text("Details") }
                .buttonStyle(MBQuietButtonStyle())
        }
    }
}

struct ProjectsFinishedTab: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var rows: ProjectRows

    var body: some View {
        let devs = rows.flatMap { r in r.board.finishedDevelopments.map { (co: r.co, f: $0) } }
        let results = rows.flatMap { r in r.board.myTenders.filter { $0.outcome != nil }.map { (co: r.co, t: $0) } }
        let jobsDone = rows.filter { !$0.board.isDeveloper && $0.board.finishedCount > 0 }
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if devs.isEmpty && results.isEmpty && jobsDone.isEmpty {
                MBEmptyState(drawing: .emptyProjects,
                             title: "Nothing finished yet. Completed jobs, sold-out developments and decided tenders collect here, with what each one earned.",
                             action: nil)
            }
            if !devs.isEmpty {
                Text("Developments · \(devs.count)").mbText(.cardTitle)
                ForEach(devs, id: \.f.id) { x in
                    MBRow(title: x.f.name, subtitle: "\(x.co.name) · sold for \(store.short(x.f.revenue, in: x.co)) · cost \(store.short(x.f.cost, in: x.co))") {
                        MBMoney(amount: x.f.revenue - x.f.cost, currency: engine.currency(for: x.co), role: .rowFigure, kind: .change)
                    }
                    .id("\(x.co.id)-\(x.f.id)")
                }
            }
            if !jobsDone.isEmpty {
                Text("Jobs and events done").mbText(.cardTitle).padding(.top, MB.Space.s)
                ForEach(jobsDone, id: \.co.id) { r in
                    MBRow(title: r.co.name, subtitle: "\(r.board.finishedCount) finished")
                }
            }
            if !results.isEmpty {
                Text("Tender results").mbText(.cardTitle).padding(.top, MB.Space.s)
                ForEach(results.prefix(12), id: \.t.id) { x in
                    MBRow(title: x.t.title.tidyMoney, subtitle: "\(x.co.name) · \(x.t.buyer) · worth \(store.short(x.t.worth, in: x.co))") {
                        MBStatusPill(text: x.t.outcome == "won" ? "Won" : x.t.outcome == "lost" ? "Lost" : "Closed", state: x.t.outcome == "won" ? .ok : .closed)
                    }
                    .id("\(x.co.id)-\(x.t.id)")
                }
            }
        }
    }
}

/// Projects across the group: running jobs, builds and events, the tenders to bid on, and what is finished.
/// Each company keeps its own Projects screen too.
struct GroupProjectsTab: View {
    enum Part: String, CaseIterable, Hashable { case active = "Active", bids = "Bids", done = "Done" }

    @Environment(GameStore.self) var store
    var engine: GameEngine
    @State private var part: Part = .active

    /// Whether any of the player's companies works on projects and tenders.
    static func applies(_ e: GameEngine) -> Bool {
        e.state.companies.contains { (c: Company) -> Bool in c.status.isLive && e.projectBoard(companyID: c.id) != nil }
    }

    var body: some View {
        let rows: ProjectRows = store.memo("group.projectRows") { (g: GameEngine) -> ProjectRows in
            g.state.companies.filter { $0.status.isLive }.compactMap { co in g.projectBoard(companyID: co.id).map { (co: co, board: $0) } }
        } ?? []
        let active: [ActiveVenture] = store.summary("group.projectActive") { (e: GameEngine) -> ActiveSummary in ActiveSummary(items: ProjectBoardRows.active(e)) }?.items ?? []
        VStack(alignment: .leading, spacing: MB.Space.l) {
            MBSegmented(selection: $part, items: Part.allCases, title: { (p: Part) -> String in p.rawValue }, style: .tabs, label: "Projects")
            Group {
                switch part {
                case .active:
                    ProjectsActiveSection(active: active, hasCompanies: !rows.isEmpty)
                case .bids:
                    ProjectsBidsTab(hasCompanies: !rows.isEmpty)
                case .done:
                    ProjectsFinishedTab(engine: engine, rows: rows)
                }
            }
            .transition(.opacity)
            .id(part)
        }
        .animation(MBMotion.tabContent, value: part)
    }
}
