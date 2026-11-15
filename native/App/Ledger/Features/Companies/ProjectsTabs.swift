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

private func percent(_ x: Double) -> Int { Int(saturating: (x * 100).rounded()) }

struct ActiveVenture: Identifiable {
    enum Kind { case job, event, build }
    var id: String
    var kind: Kind
    var title: String
    var companyID: Int
    var line: String
    var status: String
    var tone: AcctPill.Tone
    var fraction: Double
    var step: String
    var weeksLeft: Int?
    var dueWeek: Int?
    var late: Bool
    var figures: [(label: String, value: String)]
    var lineID: String?

    var glyph: String {
        switch kind {
        case .job: return Glyph.projects
        case .event: return Glyph.clock
        case .build: return Glyph.home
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

@MainActor enum ProjectBoardRows {
    static func active(_ e: GameEngine, _ store: GameStore) -> [ActiveVenture] {
        let now: Int = e.state.week
        var out: [ActiveVenture] = []
        for l in e.projectTimelines() where l.kind == .job || l.kind == .event || l.kind == .development {
            guard let co = e.state.company(l.companyID) else { continue }
            out.append(fromLine(l, co, now, store))
        }
        return out.sorted { (a: ActiveVenture, b: ActiveVenture) -> Bool in
            if a.late != b.late { return a.late }
            if a.dueWeek != b.dueWeek { return (a.dueWeek ?? Int.max) < (b.dueWeek ?? Int.max) }
            return a.title < b.title
        }
    }

    private static func lineStatus(_ l: ProjectTimeline) -> (String, AcctPill.Tone) {
        if l.overdueWeeks > 0 { return ("Late \(l.overdueWeeks) wk", l.overdueWeeks >= 2 ? .bad : .warn) }
        if l.delayed { return ("Held up", .warn) }
        if (l.progress ?? 0) <= 0 && !l.stages.contains(where: { (s: ProjectTimeline.Stage) -> Bool in s.state == .done && s.name != "Taken on" && s.name != "Booked" }) {
            return (l.kind == .development ? "Planning" : "Waiting", .neutral)
        }
        return ("On track", .good)
    }

    private static func fromLine(_ l: ProjectTimeline, _ co: Company, _ now: Int, _ store: GameStore) -> ActiveVenture {
        let done: Int = l.stages.filter { (s: ProjectTimeline.Stage) -> Bool in s.state == .done }.count
        let fraction: Double = min(1, max(0, l.progress ?? (l.stages.isEmpty ? 0 : Double(done) / Double(l.stages.count))))
        let current: ProjectTimeline.Stage? = l.stages.first { (s: ProjectTimeline.Stage) -> Bool in s.state == .current }
        let step: String = current.map { (s: ProjectTimeline.Stage) -> String in "Next: " + s.name.lowercased() } ?? (done == l.stages.count ? "Complete" : "")
        let (word, tone): (String, AcctPill.Tone) = lineStatus(l)
        let cost: (label: String, value: String) = l.costSoFar.map { (c: Double) -> (label: String, value: String) in (label: "Costs so far", value: store.short(c, in: co)) }
            ?? l.receivedSoFar.map { (r: Double) -> (label: String, value: String) in (label: "Paid so far", value: store.short(r, in: co)) } ?? (label: "Costs so far", value: "None yet")
        let dueText: String = l.dueWeek.map { (w: Int) -> String in shortDate(week: w) } ?? "None set"
        let figures: [(label: String, value: String)] = [(label: l.kind == .development ? "Expected sales" : "Value", value: store.short(l.value, in: co)), cost,
                                                         (label: "Next date", value: dueText)]
        let kind: ActiveVenture.Kind = l.kind == .development ? .build : (l.kind == .event ? .event : .job)
        return ActiveVenture(id: l.id, kind: kind, title: l.title.tidyMoney, companyID: co.id, line: "\(co.name) · \(l.subtitle)", status: word, tone: tone,
                             fraction: fraction, step: step, weeksLeft: l.dueWeek.map { (w: Int) -> Int in max(0, w - now) }, dueWeek: l.dueWeek,
                             late: l.delayed || l.overdueWeeks > 0,
                             figures: figures, lineID: l.id)
    }
}

struct ActiveVentureCard: View {
    var venture: ActiveVenture

    var body: some View {
        let v: ActiveVenture = venture
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                IconCircle(glyph: v.glyph, size: 36, tint: v.late ? Theme.warn : nil)
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(v.title).textStyle(.headline).lineLimit(2).multilineTextAlignment(.leading)
                    Text(v.kindWord + " · " + v.line).textStyle(.caption).lineLimit(1)
                }
                Spacer(minLength: Theme.Space.s)
                AcctPill(text: v.status, tone: v.tone)
            }
            ProgressLine(fraction: v.fraction, tint: v.late ? Theme.warn : Theme.gain, label: v.step.isEmpty ? "\(percent(v.fraction))% done" : v.step, value: v.timeLeft, height: 6)
            HStack(alignment: .top, spacing: Theme.Space.m) {
                ForEach(Array(v.figures.enumerated()), id: \.offset) { (_: Int, f: (label: String, value: String)) in
                    VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                        Text(f.label).textStyle(.caption, tint: Theme.inkFaint).lineLimit(1).minimumScaleFactor(0.8)
                        Text(f.value).textStyle(.body, numeric: true, weight: .medium).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(raised: true)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct ProjectsActiveSection: View {
    var active: [ActiveVenture]
    var hasCompanies: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Active").textStyle(.title)
                Spacer(minLength: Theme.Space.s)
                if !active.isEmpty { Text("\(active.count) running").textStyle(.caption, tint: Theme.inkFaint) }
            }
            if active.isEmpty {
                EmptyState(glyph: Glyph.projects, title: hasCompanies ? "Nothing is running" : "No company yet",
                           message: hasCompanies
                               ? "Project companies take jobs as requests come in, and win more through tenders under Bids."
                               : "Open a company first. Its jobs, builds and developments show here with progress and time left.")
            }
            ForEach(active) { (v: ActiveVenture) in
                if let line = v.lineID {
                    NavigationLink { ProjectTimelineDetail(lineID: line) } label: { ActiveVentureCard(venture: v) }
                        .buttonStyle(PressableStyle())
                }
            }
        }
    }
}

private struct ProjectCaps: View {
    var title: String
    var note: String = ""
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).capsLabel()
            Spacer(minLength: Theme.Space.s)
            if !note.isEmpty { Text(note).textStyle(.caption, tint: Theme.inkFaint) }
        }
        .padding(.top, Theme.Space.s)
    }
}

private struct ProjectFigures: View {
    var items: [(String, String, Color)]
    var body: some View {
        FigureRow(items: items.map { (it: (String, String, Color)) -> KeyFigures.Item in KeyFigures.Item(label: it.0, value: it.1, tint: it.2) }, columns: max(1, items.count), combineCells: true)
            .padding(.top, Theme.Space.s)
            .overlay(alignment: .top) { Hairline() }
    }
}

private struct ProjectList<Data: RandomAccessCollection, Row: View>: View where Data.Element: Identifiable {
    var data: Data
    @ViewBuilder var row: (Data.Element) -> Row
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(data.enumerated()), id: \.element.id) { (n: Int, x: Data.Element) in
                if n > 0 { Hairline() }
                row(x).padding(.vertical, Theme.Space.m)
            }
        }
    }
}

struct ProjectCardRow: View {
    var title: String
    var sub: String = ""
    var body: some View {
        LedgerRow(title: title, subtitle: sub, chevron: true, lineLimit: 3)
    }
}

struct ProjectsBidsTab: View {
    @EnvironmentObject var store: GameStore
    var engine: GameEngine
    var rows: ProjectRows
    @State private var openKey: String?
    @State private var priceIndex = 3
    @State private var higherQuality = false
    @State private var pending: PendingAction?
    private let prices: [Double] = [0.85, 0.9, 0.95, 1.0, 1.05, 1.1]

    private struct Tender: Identifiable { var id: String; var co: Company; var t: ProjectBoard.TenderRow }

    var body: some View {
        let open: [Tender] = rows.flatMap { r in r.board.tenders.filter { $0.qualifies && $0.myBid == nil }.map { Tender(id: "\(r.co.id)-\($0.id)", co: r.co, t: $0) } }
            .sorted { $0.t.weeksToBid < $1.t.weeksToBid }
        let sent: [Tender] = rows.flatMap { r in r.board.myTenders.filter { $0.outcome == nil }.map { Tender(id: "\(r.co.id)-\($0.id)", co: r.co, t: $0) } }
        let closing = open.filter { $0.t.weeksToBid <= 0 }.count
        let blocked = rows.reduce(0) { $0 + $1.board.tenders.filter { !$0.qualifies && $0.myBid == nil }.count }
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            ProjectCaps(title: "Open tenders · \(open.count)", note: closing > 0 ? "\(closing) close this week" : "")
            if open.isEmpty {
                EmptyState(glyph: Glyph.projects, title: rows.isEmpty ? "No project companies yet" : "No open tender for you",
                           message: rows.isEmpty ? "Builders and agencies bid on tenders from here. None of your companies takes projects yet." : "New tenders are posted through the weeks. More staff and equipment let you qualify for more.")
            }
            ProjectList(data: open) { (x: Tender) in tenderCard(x) }
            if blocked > 0 {
                Text("\(blocked) more \(blocked == 1 ? "tender needs" : "tenders need") requirements your firms do not meet yet.").textStyle(.caption, tint: Theme.inkFaint)
            }
            if !sent.isEmpty {
                ProjectCaps(title: "Your bids · \(sent.count)", note: "waiting for a decision")
                ProjectList(data: sent) { (x: Tender) in sentCard(x) }
            }
        }
        .confirmAction($pending)
    }

    private func tenderCard(_ x: Tender) -> some View {
        let t = x.t
        let closes = t.weeksToBid <= 0 ? "closes this week" : t.weeksToBid == 1 ? "closes next week" : "closes in \(t.weeksToBid) wk"
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.title.tidyMoney).textStyle(.body, tint: Theme.ink, weight: .medium).lineLimit(2)
                    Text("\(x.co.name) · \(t.buyer)").textStyle(.caption, tint: Theme.inkFaint).lineLimit(1)
                }
                Spacer(minLength: Theme.Space.s)
                Text(closes).textStyle(.caption, tint: t.weeksToBid <= 1 ? Theme.warn : Theme.inkFaint)
            }
            ProjectFigures(items: [("Budget", store.short(t.worth, in: x.co), Theme.ivory), ("Your cost est.", t.costEstimate.map { store.short($0, in: x.co) } ?? "n/a", Theme.ivory), ("Other bidders", t.rivals, Theme.ivory)])
            HStack(spacing: Theme.Space.s) {
                NavigationLink { ProjectTimelineDetail(lineID: "t\(x.co.id)-\(t.id)") } label: { Text("Details") }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                Button { Haptics.choose(); Motion.animate(Motion.quickAnimation) { openKey = openKey == x.id ? nil : x.id; priceIndex = 3; higherQuality = false } } label: {
                    Text(openKey == x.id ? "Close" : "Place a bid")
                }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true, tint: Theme.accent))
            }
            if openKey == x.id { bidPanel(x) }
        }
    }

    private func bidPanel(_ x: Tender) -> some View {
        let t = x.t
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text("Your price against your list price").textStyle(.caption, tint: Theme.inkFaint)
            SegmentedChoice(items: Array(prices.indices), title: { "\(Int(saturating: (prices[$0] * 100).rounded()))%" }, selection: $priceIndex)
            Toggle(isOn: $higherQuality) {
                Text("Commit to higher quality (costs about 3% more to deliver)").textStyle(.caption, tint: Theme.ink)
            }.tint(Theme.accent).frame(minHeight: 44)
            Text("Lower prices win more often on price-heavy tenders, but you deliver at that price. Bids close in \(max(0, t.weeksToBid).weeksText); the buyer decides on \(GameCalendar.dateString(week: t.awardWeek)). Writing the bid costs \(store.money(t.bidCost, in: x.co)) even if you lose.")
                .textStyle(.caption, tint: Theme.inkFaint).fixedSize(horizontal: false, vertical: true)
            Button("Send the bid") { Haptics.tap(); askBid(x) }.buttonStyle(PrimaryButtonStyle(fullWidth: true))
        }
        .padding(.top, Theme.Space.xxs)
    }

    private func askBid(_ x: Tender) {
        let t = x.t
        let pf = prices[priceIndex], hq = higherQuality
        pending = PendingAction(title: "Send this bid?",
                                message: "\(t.title.tidyMoney) at \(Int(saturating: (pf * 100).rounded()))% of your list price\(hq ? ", higher quality" : ""). Writing the bid costs \(store.money(t.bidCost, in: x.co)) from \(x.co.name) whether or not you win.",
                                button: "Send the bid", amount: t.bidCost, currency: engine.currency(for: x.co)) {
            let r = store.act { $0.bidOnTender(companyID: x.co.id, tenderID: t.id, priceFactor: pf, higherQuality: hq) }
            switch r {
            case .sent?: Haptics.success(); store.show("Bid sent. The result comes on \(GameCalendar.dateString(week: t.awardWeek)).", tone: "good"); openKey = nil
            case .notEnoughCash?: Haptics.warning(); store.show("Not enough cash in the company to write the bid.", tone: "warn")
            case .notQualified(let why)?: Haptics.warning(); store.show(why, tone: "warn")
            default: Haptics.warning(); store.show("This tender has closed.", tone: "warn")
            }
        }
    }

    private func sentCard(_ x: Tender) -> some View {
        let t = x.t
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.title.tidyMoney).textStyle(.body, tint: Theme.ink, weight: .medium).lineLimit(2)
                    Text("\(x.co.name) · \(t.buyer) · worth \(store.short(t.worth, in: x.co))").textStyle(.caption, tint: Theme.inkFaint).lineLimit(1)
                }
                Spacer(minLength: Theme.Space.s)
                Text(t.myBid.map { "Bid \(Int(saturating: ($0 * 100).rounded()))%" } ?? "Bid sent").textStyle(.caption, tint: Theme.accent)
            }
            Text("Decision on \(GameCalendar.dateString(week: t.awardWeek)). You can take the bid back until the bids close; a new one costs the writing fee again.")
                .textStyle(.caption, tint: Theme.inkFaint).fixedSize(horizontal: false, vertical: true)
            Button {
                Haptics.tap()
                store.settle(store.act { $0.withdrawBid(companyID: x.co.id, tenderID: t.id) }, "Your bid is withdrawn.", same: "The bid could not be taken back: the bidding has closed.")
            } label: { Text("Take the bid back") }.buttonStyle(SecondaryButtonStyle(size: .compact))
        }
    }
}

struct ProjectsFinishedTab: View {
    @EnvironmentObject var store: GameStore
    var engine: GameEngine
    var rows: ProjectRows

    var body: some View {
        let devs = rows.flatMap { r in r.board.finishedDevelopments.map { (co: r.co, f: $0) } }
        let results = rows.flatMap { r in r.board.myTenders.filter { $0.outcome != nil }.map { (co: r.co, t: $0) } }
        let jobsDone = rows.filter { !$0.board.isDeveloper && $0.board.finishedCount > 0 }
        if devs.isEmpty && results.isEmpty && jobsDone.isEmpty {
            EmptyState(glyph: Glyph.projects, title: "Nothing finished yet", message: "Completed jobs, sold-out developments and decided tenders collect here, with what each one earned.")
        }
        if !devs.isEmpty {
            ProjectCaps(title: "Developments · \(devs.count)")
            ForEach(Array(devs.enumerated()), id: \.offset) { n, x in
                let profit = x.f.revenue - x.f.cost
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(x.f.name).textStyle(.body, tint: Theme.ink, weight: .medium).lineLimit(1)
                        Text("\(x.co.name) · sold for \(store.short(x.f.revenue, in: x.co)) · cost \(store.short(x.f.cost, in: x.co))").textStyle(.caption, tint: Theme.inkFaint).lineLimit(2)
                    }
                    Spacer(minLength: Theme.Space.s)
                    Text((profit < 0 ? "−" : "+") + store.short(abs(profit), in: x.co)).textStyle(.headline, tint: profit < 0 ? Theme.loss : Theme.gain, numeric: true, weight: .semibold)
                }
                .padding(.vertical, Theme.Space.m)
                .overlay(alignment: .top) { if n > 0 { Hairline() } }
            }
        }
        if !jobsDone.isEmpty {
            ProjectCaps(title: "Jobs and events done")
            ForEach(jobsDone, id: \.co.id) { r in
                ProjectCardRow(title: r.co.name, sub: "\(r.board.finishedCount) finished")
            }
        }
        if !results.isEmpty {
            ProjectCaps(title: "Tender results")
            ForEach(Array(results.prefix(12).enumerated()), id: \.offset) { n, x in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(x.t.title.tidyMoney).textStyle(.body, tint: Theme.ink).lineLimit(1)
                        Text("\(x.co.name) · \(x.t.buyer) · worth \(store.short(x.t.worth, in: x.co))").textStyle(.caption, tint: Theme.inkFaint).lineLimit(1)
                    }
                    Spacer(minLength: Theme.Space.s)
                    AcctPill(text: x.t.outcome == "won" ? "Won" : x.t.outcome == "lost" ? "Lost" : "Closed", tone: x.t.outcome == "won" ? .good : .neutral)
                }
                .padding(.vertical, Theme.Space.m)
                .overlay(alignment: .top) { if n > 0 { Hairline() } }
            }
        }
    }
}

/// Projects across the group: running jobs, builds and events, the tenders to bid on, and what is finished.
/// Each company keeps its own Projects screen too.
struct GroupProjectsTab: View {
    enum Part: String, CaseIterable, Hashable { case active = "Active", bids = "Bids", done = "Done" }

    @EnvironmentObject var store: GameStore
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
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            SegmentedPill(items: Part.allCases, title: { (p: Part) -> String in p.rawValue }, selection: $part, identifier: { (p: Part) -> String in "group-projects-\(p.rawValue)" })
            switch part {
            case .active:
                ProjectsActiveSection(active: ProjectBoardRows.active(engine, store), hasCompanies: !rows.isEmpty)
            case .bids:
                ProjectsBidsTab(engine: engine, rows: rows)
            case .done:
                ProjectsFinishedTab(engine: engine, rows: rows)
            }
        }
    }
}
