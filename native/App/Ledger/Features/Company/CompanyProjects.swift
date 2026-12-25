import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

extension ProjectBoard: @retroactive @unchecked Sendable {}
extension ProjectBoard.TenderRow: @retroactive @unchecked Sendable {}

enum ProjectTab: String, CaseIterable, Hashable { case running = "Running", bids = "Open bids", done = "Finished" }

enum ProjectWords {
    static func jobsHeadline(count: Int, late: Int, isEvent: Bool) -> String {
        if count == 0 { return isEvent ? "Nothing booked" : "No job on the go" }
        let what = isEvent ? Figures.counted(count, "booking", "bookings") : Figures.counted(count, "job", "jobs")
        return late == 0 ? "\(what), all on time" : "\(what), \(late) late"
    }

    static func developmentsHeadline(count: Int, held: Int) -> String {
        if count == 0 { return "No development running" }
        let what = Figures.counted(count, "development", "developments")
        return held == 0 ? "\(what) under way" : "\(what), \(held) held up"
    }

    static func bidsHeadline(open: Int, waiting: Int) -> String {
        if open > 0 { return Figures.counted(open, "tender", "tenders") + " open" }
        return waiting > 0 ? Figures.counted(waiting, "bid", "bids") + " waiting" : "No tender open"
    }

    static func finishedHeadline(count: Int, isDeveloper: Bool, isEvent: Bool) -> String {
        if count == 0 { return "Nothing finished yet" }
        if isDeveloper { return Figures.counted(count, "development", "developments") + " sold out" }
        return isEvent ? Figures.counted(count, "event", "events") + " delivered" : Figures.counted(count, "job", "jobs") + " finished"
    }

    static func jobStatus(overdue: Int, held: Bool, started: Bool, dated: Bool, isEvent: Bool) -> String {
        if overdue > 0 { return "Late \(overdue) wk" }
        if held { return "Held up" }
        if !started { return isEvent ? "Not started" : "Waiting its turn" }
        return dated ? "On time" : "Under way"
    }

    static func stage(_ stage: String, weeksLeft: Int, held: Bool) -> String {
        switch stage {
        case "zoning": return "Permit · \(weeksLeft) wk left"
        case "build": return "Building · \(weeksLeft) wk left" + (held ? " · held up" : "")
        case "sell": return "Selling"
        default: return "Done"
        }
    }

    static func weeks(_ range: ClosedRange<Int>) -> String {
        range.lowerBound == range.upperBound ? Figures.counted(range.lowerBound, "week", "weeks") : "\(range.lowerBound)–\(range.upperBound) weeks"
    }
}

struct ProjectRunRow: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var detail: String
    var late: Bool
    var progress: Double
    var figure: String
    var due: String
}

struct ProjectPageSummary: ScreenSummary {
    var board: ProjectBoard?
    var running: [ProjectRunRow]
    var open: [TenderBid]
    var waiting: [TenderBid]
    var late: Int

    @MainActor static func make(_ e: GameEngine, companyID: Int) -> ProjectPageSummary {
        guard let co = e.state.company(companyID), let board = e.projectBoard(companyID: companyID) else {
            return ProjectPageSummary(board: nil, running: [], open: [], waiting: [], late: 0)
        }
        let lines: [ProjectTimeline] = e.projectTimelines().filter { (l: ProjectTimeline) -> Bool in
            l.companyID == companyID && (l.kind == .job || l.kind == .event || l.kind == .development)
        }
        var late = 0
        let running: [ProjectRunRow] = lines.map { (l: ProjectTimeline) -> ProjectRunRow in
            let behind: Bool = l.delayed || l.overdueWeeks > 0
            if behind { late += 1 }
            if l.kind == .development, let d = board.developments.first(where: { (d: ProjectBoard.DevelopmentRow) -> Bool in "d\(companyID)-\(d.id)" == l.id }) {
                return ProjectRunRow(id: l.id, title: l.title, detail: ProjectWords.stage(d.stage, weeksLeft: d.weeksLeft, held: d.delayWeeks > 0), late: behind,
                                     progress: l.progress ?? 0, figure: "\(d.sold) of \(d.units)", due: "sold")
            }
            let done: Double = l.progress ?? 0
            let status: String = ProjectWords.jobStatus(overdue: l.overdueWeeks, held: l.delayed, started: done > 0, dated: l.dueWeek != nil, isEvent: l.kind == .event)
            let due: String = l.dueWeek.map { (w: Int) -> String in (l.kind == .event ? "on " : "due ") + shortDate(week: w) } ?? ""
            return ProjectRunRow(id: l.id, title: l.title, detail: "\(status) · \(l.subtitle)", late: behind, progress: done,
                                 figure: Figures.percent(min(1, max(0, done)), decimals: 0), due: due)
        }
        let open: [TenderBid] = board.tenders.map { (t: ProjectBoard.TenderRow) -> TenderBid in TenderBid.job(t, company: co, engine: e) }
        let listed: Set<Int> = Set(board.tenders.map { $0.id })
        let waiting: [TenderBid] = board.myTenders.filter { $0.outcome == nil && !listed.contains($0.id) }
            .map { (t: ProjectBoard.TenderRow) -> TenderBid in TenderBid.job(t, company: co, engine: e) }
        return ProjectPageSummary(board: board, running: running, open: open, waiting: waiting, late: late)
    }
}

struct ProjectFigure: Equatable, Identifiable {
    var value: String
    var label: String
    var id: String { label }
}

struct ProjectFigureRow: View {
    var figures: [ProjectFigure]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
            : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.s))
        layout {
            ForEach(figures) { (f: ProjectFigure) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(f.value).mbText(.name).lineLimit(1).minimumScaleFactor(0.6)
                    Text(f.label).mbText(.caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .mbCard(lift: .flat)
    }
}

struct CompanyProjects: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var tab: ProjectTab = .running
    @State private var starting = false

    var body: some View {
        let id = company.id
        let summary: ProjectPageSummary? = store.summary("board.\(id)") { (e: GameEngine) -> ProjectPageSummary in ProjectPageSummary.make(e, companyID: id) }
        if let summary, let board = summary.board {
            page(summary, board)
                .navigationDestination(isPresented: $starting) {
                    DevelopmentStartPage(companyID: id).modifier(CompanyColours(companyID: id))
                }
        } else {
            MBEmptyState(drawing: .emptyProjects, title: "This business takes no jobs or developments.", action: nil)
        }
    }

    private func page(_ summary: ProjectPageSummary, _ board: ProjectBoard) -> some View {
        let tabs: [ProjectTab] = board.isDeveloper ? [.running, .done] : ProjectTab.allCases
        let current: ProjectTab = tabs.contains(tab) ? tab : .running
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBArt(EmpireArt.trade(company.type), contentMode: .fit)
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .accessibilityHidden(true)
            MBSegmented(selection: $tab, items: tabs, title: { (t: ProjectTab) -> String in t.rawValue }, style: .tabs,
                        label: board.isDeveloper ? "Developments" : "Jobs", identifier: { (t: ProjectTab) -> String in "project-tab-\(t)" })
            VStack(alignment: .leading, spacing: MB.Space.m) {
                switch current {
                case .running:
                    if board.isDeveloper { developments(summary, board) } else { jobs(summary, board) }
                case .bids:
                    bids(summary, board)
                case .done:
                    finished(board)
                }
            }
            .mbSectionSlide(current, in: tabs)
        }
    }

    private func headline(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(text).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            MBHairline()
        }
    }

    private func runRows(_ rows: [ProjectRunRow]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { (r: ProjectRunRow) in
                NavigationLink { ProjectTimelineDetail(lineID: r.id) } label: { ProjectRunLine(row: r) }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("project-active-\(r.id)")
                MBHairline()
            }
        }
    }

    private static func ahead(_ board: ProjectBoard) -> String {
        board.weeksBooked < 0.2 ? "0 wk" : String(format: "%.1f wk", board.weeksBooked)
    }

    @ViewBuilder private func jobs(_ summary: ProjectPageSummary, _ board: ProjectBoard) -> some View {
        let all: [ProjectBoard.JobRow] = board.jobs + board.queuedJobs
        headline(ProjectWords.jobsHeadline(count: all.count, late: summary.late, isEvent: board.isEvent))
        if all.isEmpty {
            MBEmptyState(drawing: .emptyProjects,
                         title: board.hoursPerWeek > 0 ? "Nothing booked yet. Requests come in through the week; marketing and a good name bring more." : "The firm cannot take work yet: check staff and equipment under Operations.")
        } else {
            runRows(summary.running)
            let worth: Double = all.reduce(0) { $0 + $1.value }
            let kept: Double = all.reduce(0) { $0 + $1.value * $1.margin }
            ProjectFigureRow(figures: [
                ProjectFigure(value: store.compact(worth, in: company), label: "worth together"),
                ProjectFigure(value: Figures.percent(worth > 0 ? kept / worth : 0, decimals: 0), label: "you keep before pay"),
                board.people > 0 ? ProjectFigure(value: "\(board.peopleBusy) of \(board.people)", label: "people busy")
                    : ProjectFigure(value: Self.ahead(board), label: board.isEvent ? "booked" : "booked ahead")
            ])
        }
        VStack(alignment: .leading, spacing: 0) {
            MBRow(title: "Still to be paid") { MBMoney(amount: board.outstandingPayments, currency: engine.currency(for: company), role: .rowFigure, kind: .amount) }
            MBHairline()
            MBRow(title: "Hours booked") {
                Text("\(Int(saturating: board.bookedHours.rounded())) of \(Int(saturating: board.hoursPerWeek.rounded())) h a week, \(Self.ahead(board)) ahead").mbText(.caption, color: MB.ink)
            }
            MBHairline()
            MBRow(title: "Requests taken in the last 7 days") {
                Text("\(board.lastWeekTaken) of \(board.lastWeekRequests)").mbText(.caption, color: MB.ink)
            }
        }
        Button("Find more work") {
            MBHaptics.play(.tick)
            if ProjectTenders.catalog[company.type] != nil { tab = .bids } else { store.openCompany(company.id, section: .marketing) }
        }
        .buttonStyle(MBPrimaryButtonStyle())
        .accessibilityIdentifier("project-find-work")
        Text(board.isEvent
             ? "Clients pay 30% when they book, the rest after the event. A booking is turned away if the team cannot prepare in time."
             : "Short jobs pay when done; big ones 30% at the start, 40% halfway, the rest at the end. Business clients pay weeks later. Requests stop at three weeks booked.")
            .mbText(.caption)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func developments(_ summary: ProjectPageSummary, _ board: ProjectBoard) -> some View {
        let active: [ProjectBoard.DevelopmentRow] = board.developments
        headline(ProjectWords.developmentsHeadline(count: active.count, held: summary.late))
        if active.isEmpty {
            MBEmptyState(drawing: .emptyProjects, title: "No development yet. Buy land, wait for zoning, build, then sell.",
                         actionTitle: "Start a development", action: { starting = true })
                .accessibilityIdentifier("empty-projects")
        } else {
            runRows(summary.running)
            let tied: Double = active.reduce(0) { $0 + $1.workInProgress }
            ProjectFigureRow(figures: [
                ProjectFigure(value: store.compact(tied, in: company), label: "tied up in work"),
                ProjectFigure(value: "\(active.count)", label: "running"),
                ProjectFigure(value: "\(board.finishedCount)", label: "sold out")
            ])
            Button("Start a development") { MBHaptics.play(.tick); starting = true }
                .buttonStyle(MBPrimaryButtonStyle())
        }
    }

    @ViewBuilder private func bids(_ summary: ProjectPageSummary, _ board: ProjectBoard) -> some View {
        headline(ProjectWords.bidsHeadline(open: summary.open.filter { $0.myBid == nil }.count,
                                           waiting: summary.open.filter { $0.myBid != nil }.count + summary.waiting.count))
        if ProjectTenders.catalog[company.type] == nil {
            MBEmptyState(drawing: .emptyProjects, title: "This trade has no tenders. Work comes in as requests.", action: nil)
        } else {
            if board.hasManager {
                HStack {
                    Text("Manager bids on tenders").mbText(.name)
                    Spacer(minLength: MB.Space.s)
                    MBSwitch(isOn: Binding(get: { board.managerBids }, set: { (on: Bool) -> Void in
                        if store.act({ $0.setManagerBids(companyID: company.id, on: on) }) != nil {
                            store.saved(on ? "your manager now bids on tenders" : "you bid on tenders yourself")
                        }
                    }), label: "Manager bids on tenders")
                }
                .frame(minHeight: MB.Space.touch)
            }
            if summary.open.isEmpty {
                Text("Nothing is open for tender right now. New ones come every few weeks.").mbText(.caption)
            }
            tenderRows(summary.open)
            if !summary.waiting.isEmpty {
                Text("Waiting for a decision").mbText(.caption).padding(.top, MB.Space.xs)
                tenderRows(summary.waiting)
            }
        }
    }

    private func tenderRows(_ list: [TenderBid]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(list) { (b: TenderBid) in
                Button { MBHaptics.play(.tick); store.push(.tenderTalk(b)) } label: {
                    MBRow(title: b.title,
                          subtitle: !b.qualifies && b.reason != nil ? "Needs \(b.reason ?? "")" : "\(b.buyer) · about \(store.compact(b.worthTotal, in: company))",
                          chevron: true) {
                        if let mine = b.myBid {
                            MBStatusPill(text: "Bid \(Figures.percent(mine, decimals: 0))", state: .live)
                        } else {
                            Text("\(b.weeksToBid) wk to bid").mbText(.caption, color: b.weeksToBid <= 1 ? MB.caution : MB.inkSoft)
                        }
                    }
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("tender-bid-open-\(b.tenderID)")
                MBHairline()
            }
        }
    }

    @ViewBuilder private func finished(_ board: ProjectBoard) -> some View {
        headline(ProjectWords.finishedHeadline(count: board.finishedCount, isDeveloper: board.isDeveloper, isEvent: board.isEvent))
        if board.isDeveloper {
            ForEach(board.finishedDevelopments, id: \.id) { (f: ProjectBoard.FinishedRow) in
                MBRow(title: f.name, subtitle: "sold for \(store.compact(f.revenue, in: company)) · cost \(store.compact(f.cost, in: company))") {
                    MBMoney(amount: f.revenue - f.cost, currency: engine.currency(for: company), role: .rowFigure, kind: .change)
                }
                MBHairline()
            }
        } else {
            let results: [ProjectBoard.TenderRow] = board.myTenders.filter { $0.outcome != nil }
            if !results.isEmpty {
                Text("Tender results").mbText(.caption)
                ForEach(Array(results.prefix(5)), id: \.id) { (t: ProjectBoard.TenderRow) in
                    MBRow(title: t.title, subtitle: t.buyer) {
                        MBStatusPill(text: t.outcome == "won" ? "Won" : t.outcome == "lost" ? "Lost" : "Closed", state: t.outcome == "won" ? .ok : .closed)
                    }
                    MBHairline()
                }
            }
        }
    }
}

private struct ProjectRunLine: View {
    var row: ProjectRunRow

    var body: some View {
        MBRow(title: row.title, subtitle: row.detail, leading: {
            MBIconView(.projects, size: MB.Icon.m, color: row.late ? MB.caution : MB.brass)
        }, trailing: {
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                Text(row.figure).mbText(.rowFigure, color: row.late ? MB.caution : MB.ink)
                if !row.due.isEmpty { Text(row.due).mbText(.caption) }
            }
        })
        .onChange(of: row.progress) { (old: Double, new: Double) in
            if old < 1 && new >= 1 { MBHaptics.play(.stamp) }
        }
    }
}

private struct BidOddsInput: Equatable {
    var percent: Double
    var quality: Bool
    var week: Int
    var sent: Double?
}

struct BidPageSummary: ScreenSummary {
    var row: ProjectBoard.TenderRow?
    var weeks: ClosedRange<Int>?

    @MainActor static func make(_ e: GameEngine, companyID: Int, tenderID: Int) -> BidPageSummary {
        let board = e.projectBoard(companyID: companyID)
        let rows: [ProjectBoard.TenderRow] = (board?.tenders ?? []) + (board?.myTenders ?? [])
        return BidPageSummary(row: rows.first { $0.id == tenderID && $0.outcome == nil }, weeks: e.tenderWorkWeeks(companyID: companyID))
    }
}

struct JobBidPage: View {
    var bid: TenderBid

    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var percent = 100.0
    @State private var quality = false
    @State private var chance: Double?

    private static let limits: ClosedRange<Double> = (MBTalkRouter.tenderFactors.lowerBound * 100).rounded()...(MBTalkRouter.tenderFactors.upperBound * 100).rounded()

    var body: some View {
        let companyID: Int = bid.companyID
        let tenderID: Int = bid.tenderID
        let found: BidPageSummary? = store.summary("bid.\(bid.id)") { (e: GameEngine) -> BidPageSummary in
            BidPageSummary.make(e, companyID: companyID, tenderID: tenderID)
        }
        MBTaskPage(title: "Bid", subtitle: bid.companyName) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                CompanyPageArt(height: 210) { MBArtCover(key: .file("moment.tender")) }
                Text(bid.title).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let row = found?.row {
                    content(row, found?.weeks)
                } else {
                    Text("This tender has closed.").mbText(.body, color: MB.inkSoft)
                }
            }
            if let row = found?.row, row.qualifies {
                Color.clear.frame(height: 0).mbSheetFooter { footer(row) }
            }
        }
        .task(id: BidOddsInput(percent: percent, quality: quality, week: store.engine?.state.week ?? 0, sent: found?.row?.myBid)) {
            let mine: Double? = found?.row?.myBid
            chance = store.engine?.tenderChance(companyID: companyID, tenderID: tenderID, priceFactor: mine ?? percent / 100,
                                                higherQuality: mine == nil ? quality : (found?.row?.myBidHigherQuality ?? false))
        }
        .modifier(CompanyColours(companyID: companyID))
    }

    private func money(_ v: Double) -> String {
        guard let co = store.engine?.state.company(bid.companyID) else { return "\(Int(saturating: v))" }
        return store.amount(v, in: co)
    }

    @ViewBuilder private func content(_ row: ProjectBoard.TenderRow, _ weeks: ClosedRange<Int>?) -> some View {
        let factor: Double = row.myBid ?? percent / 100
        let price: Double = row.worth * factor
        Text("\(row.buyer) wants a price. Bids close in \(Figures.counted(row.weeksToBid, "week", "weeks")), decided \(GameCalendar.dateString(week: row.awardWeek)). Other bidders: \(row.rivals.lowercased()).")
            .mbText(.body, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
        if !row.qualifies {
            Text("The buyer needs \(row.requirement ?? "more from your firm").").mbText(.body, color: MB.caution)
        }
        HStack(alignment: .firstTextBaseline) {
            Text(row.myBid == nil ? "Your price" : "Your bid is in").mbText(.name)
            Spacer(minLength: MB.Space.s)
            Text("\(money(price)) · \(Figures.percent(factor, decimals: 0))").mbText(.rowFigure).monospacedDigit().contentTransition(.numericText())
        }
        if row.myBid == nil && row.qualifies {
            MBSlider(value: $percent, range: Self.limits, step: 5, marks: [], label: "Your price")
            HStack {
                Text("Win more").mbText(.caption)
                Spacer(minLength: MB.Space.s)
                Text("Earn more").mbText(.caption)
            }
        }
        if row.qualifies, let chance {
            HStack {
                Text("Chance to win").mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text(Figures.percent(chance, decimals: 0)).mbText(.rowFigure).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            MBProgressBar(fraction: chance, height: 8)
        }
        ProjectFigureRow(figures: figures(row, price, weeks))
        VStack(alignment: .leading, spacing: 0) {
            MBRow(title: "Scored on") {
                Text(row.priceWeight >= 1 ? "Price only" : "Price \(Figures.percent(row.priceWeight, decimals: 0)) · quality \(Figures.percent(1 - row.priceWeight, decimals: 0))")
                    .mbText(.caption, color: MB.ink)
            }
            MBHairline()
            MBRow(title: "Writing the bid costs") { Text(money(row.bidCost)).mbText(.caption, color: MB.ink) }
            MBHairline()
            if row.myBid == nil && row.qualifies {
                HStack {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Commit to higher quality").mbText(.name)
                        Text("Raises your quality score").mbText(.caption)
                    }
                    Spacer(minLength: MB.Space.s)
                    MBSwitch(isOn: $quality, label: "Commit to higher quality")
                }
                .padding(.vertical, MB.Space.s)
            } else if row.myBid != nil && row.myBidHigherQuality {
                MBRow(title: "Higher quality promised")
            }
        }
        Text(MBTalkRouter.riskText(bid)).mbText(.caption).fixedSize(horizontal: false, vertical: true)
    }

    private func figures(_ row: ProjectBoard.TenderRow, _ price: Double, _ weeks: ClosedRange<Int>?) -> [ProjectFigure] {
        var out: [ProjectFigure] = []
        if let cost = row.costEstimate {
            out.append(ProjectFigure(value: money(cost), label: "materials cost you"))
            out.append(ProjectFigure(value: (price >= cost ? "+" : "") + money(price - cost), label: "you keep before pay"))
        }
        if let weeks { out.append(ProjectFigure(value: ProjectWords.weeks(weeks), label: "to finish")) }
        return out
    }

    @ViewBuilder private func footer(_ row: ProjectBoard.TenderRow) -> some View {
        if row.myBid == nil {
            MBConfirmButton(title: "Send the bid", doneTitle: "Sent", tone: .gold, identifier: "tender-send") { send() }
        } else {
            Button("Take the bid back") { withdraw() }
                .buttonStyle(MBNegativeButtonStyle(size: .large))
                .accessibilityIdentifier("tender-withdraw")
        }
    }

    private func send() {
        let factor: Double = percent / 100
        let higher: Bool = quality
        switch store.act({ $0.bidOnTender(companyID: bid.companyID, tenderID: bid.tenderID, priceFactor: factor, higherQuality: higher) }) {
        case .sent?:
            store.show("Bid sent at \(Figures.percent(factor, decimals: 0)) of list. The result comes on \(GameCalendar.dateString(week: bid.awardWeek)).", tone: "good")
            dismiss()
        case .notEnoughCash?:
            MBHaptics.play(.refuse)
            store.show("Not enough in your account to write the bid (\(money(bid.bidCost))).", tone: "warn")
        case .notQualified(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        default:
            MBHaptics.play(.refuse)
            store.show("This tender has closed.", tone: "warn")
        }
    }

    private func withdraw() {
        _ = store.settle(store.act { $0.withdrawBid(companyID: bid.companyID, tenderID: bid.tenderID) },
                         "Your bid is withdrawn.", same: "The bid could not be taken back: the bidding has closed.")
    }
}

private struct DevQuoteInput: Equatable {
    var size: Double
    var financed: Bool
}

struct DevelopmentStartPage: View {
    var companyID: Int

    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var sizeIndex = 2
    @State private var financed = true
    @State private var quote: ProjectDeveloper.Quote?
    private let sizes: [(name: String, factor: Double)] = [("Small", 0.4), ("Half", 0.5), ("Full", 1.0)]

    var body: some View {
        let size = sizes[sizeIndex].factor
        let company: Company? = store.engine?.state.company(companyID)
        MBTaskPage(title: "Start a development", subtitle: company?.name ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MBArt(EmpireArt.trade(company?.type ?? ""), contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .frame(height: 160)
                    .accessibilityHidden(true)
                MBSegmented(selection: $sizeIndex, items: [0, 1, 2], title: { sizes[$0].name }, style: .tabs, label: "Size")
                HStack {
                    Text("Construction loan (up to 70% of the building)").mbText(.caption, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    MBSwitch(isOn: $financed, label: "Construction loan")
                }
                if let q = quote, let co = company {
                    MBRow(title: "Land") { Text(store.compact(q.land, in: co)).mbText(.caption, color: MB.ink) }
                    MBRow(title: "Building") { Text(store.compact(q.build, in: co)).mbText(.caption, color: MB.ink) }
                    MBRow(title: "Units") { Text("\(q.units) at about \(store.compact(q.unitPrice, in: co))").mbText(.caption, color: MB.ink) }
                    MBRow(title: "Cash needed now") { Text(store.amount(q.cashNow, in: co)).mbText(.caption, color: MB.ink) }
                    if q.financed { MBRow(title: "Loan") { Text(store.compact(q.loanAmount, in: co)).mbText(.caption, color: MB.ink) } }
                    MBRow(title: "Brings in, if all sold") { Text(store.compact(q.expectedRevenue, in: co)).mbText(.caption, color: MB.ink) }
                }
                Text("Zoning takes about six months and can be refused.").mbText(.caption, color: MB.caution)
                Text("Building takes about 16 months and costs can overrun.").mbText(.caption, color: MB.caution)
                Text("The first income arrives roughly two years after you start, so keep cash for the wait.").mbText(.caption, color: MB.caution)
            }
            Color.clear.frame(height: 0).mbSheetFooter {
                MBConfirmButton(title: "Buy the land · \(cashNow(company))", doneTitle: "Started", tone: .gold) { start() }.direct()
            }
        }
        .task(id: DevQuoteInput(size: size, financed: financed)) {
            quote = store.engine?.developmentQuote(companyID: companyID, size: size, financed: financed)
        }
    }

    private func cashNow(_ co: Company?) -> String {
        guard let q = quote, let co else { return "" }
        return store.amount(q.cashNow, in: co)
    }

    private func start() {
        let size = sizes[sizeIndex].factor
        let fin = financed
        switch store.act({ $0.startDevelopment(companyID: companyID, size: size, financed: fin) }) {
        case .started?: store.show("Development started. Zoning takes about six months.", tone: "good"); dismiss()
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("Not enough in your account.", tone: "warn")
        case .loanRefused?: MBHaptics.play(.refuse); store.show("The bank will not lend that much. Try a smaller development or fund it with equity.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("The company must be open to start a development.", tone: "warn")
        }
    }
}
