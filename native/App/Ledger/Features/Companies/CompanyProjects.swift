import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

extension ProjectBoard: @retroactive @unchecked Sendable {}

struct ProjectBoardSummary: ScreenSummary {
    var board: ProjectBoard?
    var tenders: [TenderBid]
}

struct CompanyProjects: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company

    var body: some View {
        let id = company.id
        let summary = store.summary("board.\(id)") { (e: GameEngine) -> ProjectBoardSummary in
            guard let co = e.state.company(id), let board = e.projectBoard(companyID: id) else { return ProjectBoardSummary(board: nil, tenders: []) }
            return ProjectBoardSummary(board: board, tenders: board.tenders.map { TenderBid.job($0, company: co, engine: e) })
        }
        if let board = summary?.board {
            if board.isDeveloper {
                DevelopmentList(engine: engine, company: company, board: board)
            } else {
                JobList(engine: engine, company: company, board: board, bids: summary?.tenders ?? [])
            }
        } else {
            MBEmptyState(drawing: .emptyProjects, title: "This business does not take projects.", action: nil)
        }
    }
}

private struct JobList: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var board: ProjectBoard
    var bids: [TenderBid]

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            figures
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text(board.isEvent ? "Bookings" : "Jobs on the go").mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    Text("last week \(board.lastWeekTaken) of \(board.lastWeekRequests) requests taken").mbText(.caption)
                }
                if board.jobs.isEmpty && board.queuedJobs.isEmpty {
                    MBEmptyState(drawing: .emptyProjects,
                                 title: board.hoursPerWeek > 0 ? "Nothing booked yet. Requests come in through the week; marketing and a good name bring more." : "The firm cannot take work yet: check staff and equipment under Operations.")
                }
                ForEach(board.jobs, id: \.id) { (j: ProjectBoard.JobRow) in jobCard(j) }
                if !board.queuedJobs.isEmpty {
                    Text("Waiting their turn").mbText(.caption).padding(.top, MB.Space.xs)
                    ForEach(board.queuedJobs, id: \.id) { (j: ProjectBoard.JobRow) in jobCard(j) }
                }
                Text(terms).mbText(.caption).fixedSize(horizontal: false, vertical: true)
            }
            tenders
        }
    }

    private var figures: some View {
        let bookedValue: String = board.weeksBooked < 0.2 ? "Nothing yet" : String(format: "%.1f wk", board.weeksBooked)
        let hours: String = "\(Int(saturating: board.bookedHours.rounded())) of \(Int(saturating: board.hoursPerWeek.rounded())) h a week"
        let currency: Currency = engine.currency(for: company)
        return HStack(alignment: .top, spacing: MB.Space.s) {
            tile(board.isEvent ? "Booked" : "Booked ahead") {
                Text(bookedValue).mbText(.name, color: board.weeksBooked > 3 ? MB.caution : MB.ink)
                Text(hours).mbText(.caption)
            }
            tile("Still to be paid") {
                MBMoney(amount: board.outstandingPayments, currency: currency, role: .cardFigure, kind: .amount)
                Text("on jobs in hand").mbText(.caption)
            }
            tile(board.isEvent ? "Delivered" : "Finished") {
                Text("\(board.finishedCount)").mbText(.name)
                Text("since opening").mbText(.caption)
            }
        }
        .padding(MB.Space.s)
        .mbCard()
    }

    private func tile<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption).lineLimit(1)
            content()
        }
        .padding(MB.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbWell()
    }

    private var terms: String {
        board.isEvent
            ? "Clients pay 30% when they book, the rest after the event. A booking is turned away if the team cannot prepare in time."
            : "Short jobs pay when done; big ones 30% at the start, 40% halfway, the rest at the end. Business clients pay weeks later. Requests stop at three weeks booked."
    }

    private func jobCard(_ j: ProjectBoard.JobRow) -> some View {
        let currency: Currency = engine.currency(for: company)
        return HStack(alignment: .center, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(j.title.tidyMoney).mbText(.name).lineLimit(1)
                Text(subtitle(j)).mbText(.caption).lineLimit(1)
                if j.held { MBStatusPill(text: "Held up", state: .tight) }
            }
            Spacer(minLength: MB.Space.s)
            if j.started {
                MBRingGauge(value: j.progress, label: "\(Int(saturating: j.hoursDone.rounded())) of \(Int(saturating: j.hours.rounded())) h",
                            tone: j.held ? .caution : .gain, size: .s44)
                    .mbGaugeSettle(j.progress)
            }
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                MBMoney(amount: j.value, currency: currency, role: .rowFigure, kind: .amount)
                Text("margin before pay \(Int(saturating: (j.margin * 100).rounded()))%").mbText(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    private func subtitle(_ j: ProjectBoard.JobRow) -> String {
        var parts = [j.client]
        if let w = j.dueWeek, board.isEvent { parts.append("on \(GameCalendar.dateString(week: w))") }
        else { parts.append("\(Int(saturating: j.quotedHours.rounded())) h"); if j.isPublic { parts.append("public client") } }
        if j.paid > 0 { parts.append("paid \(store.short(j.paid, in: company))") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var tenders: some View {
        if ProjectTenders.catalog[company.type] != nil {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Tenders").mbText(.cardTitle)
                if board.hasManager {
                    HStack {
                        Text("Manager bids on tenders").mbText(.caption, color: MB.ink)
                        Spacer(minLength: MB.Space.s)
                        MBSwitch(isOn: Binding(get: { board.managerBids }, set: { (on: Bool) -> Void in
                            if store.act({ $0.setManagerBids(companyID: company.id, on: on) }) != nil {
                                store.saved(on ? "your manager now bids on tenders" : "you bid on tenders yourself")
                            }
                        }), label: "Manager bids on tenders")
                    }
                }
                if bids.isEmpty {
                    Text("Nothing is open for tender right now. New ones come every few weeks.").mbText(.caption)
                }
                ForEach(bids) { (b: TenderBid) in
                    TenderCard(bid: b) { store.push(.tenderTalk(b)) }
                }
                let results = board.myTenders.filter { $0.outcome != nil }
                if !results.isEmpty {
                    Text("Results").mbText(.caption).padding(.top, MB.Space.xs)
                    ForEach(Array(results.prefix(5)), id: \.id) { (t: ProjectBoard.TenderRow) in
                        MBRow(title: t.title.tidyMoney, subtitle: t.buyer) {
                            MBStatusPill(text: t.outcome == "won" ? "Won" : t.outcome == "lost" ? "Lost" : "Closed", state: t.outcome == "won" ? .ok : .closed)
                        }
                    }
                }
            }
        }
    }
}

private struct DevQuoteInput: Equatable {
    var size: Double
    var financed: Bool
}

private struct DevelopmentList: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var board: ProjectBoard
    @State private var sizeIndex = 2
    @State private var financed = true
    @State private var showStart = false
    @State private var quote: ProjectDeveloper.Quote?
    private let sizes: [(name: String, factor: Double)] = [("Small", 0.4), ("Half", 0.5), ("Full", 1.0)]

    var body: some View {
        let active = board.developments
        let currency: Currency = engine.currency(for: company)
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            figures(active, currency)
            HStack(alignment: .firstTextBaseline) {
                Text("Developments").mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                Button("Start a project") { showStart = true }.buttonStyle(MBSecondaryButtonStyle(size: .small))
            }
            if active.isEmpty {
                MBEmptyState(drawing: .emptyProjects, title: "No project yet. Buy land, wait for zoning, build, then sell.",
                             actionTitle: "Start a project", action: { showStart = true })
                .mbCard()
                .accessibilityIdentifier("empty-projects")
            }
            ForEach(active, id: \.id) { (p: ProjectBoard.DevelopmentRow) in projectCard(p) }
            if !board.finishedDevelopments.isEmpty {
                Text("Finished").mbText(.cardTitle).padding(.top, MB.Space.xs)
                ForEach(board.finishedDevelopments, id: \.id) { f in
                    MBRow(title: f.name, subtitle: "sold for \(store.short(f.revenue, in: company)) · cost \(store.short(f.cost, in: company))") {
                        MBMoney(amount: f.revenue - f.cost, currency: currency, role: .rowFigure, kind: .change)
                    }
                }
            }
        }
        .mbSheet(isPresented: $showStart, title: "Start a development", detent: .fit) { startSheet }
    }

    private func figures(_ active: [ProjectBoard.DevelopmentRow], _ currency: Currency) -> some View {
        let tied: Double = active.reduce(0) { $0 + $1.workInProgress }
        return HStack(alignment: .top, spacing: MB.Space.s) {
            figureTile("Running") {
                Text("\(active.count)").mbText(.name)
                Text("developments").mbText(.caption)
            }
            figureTile("Tied up in work") {
                MBMoney(amount: tied, currency: currency, role: .cardFigure, kind: .amount)
                Text("land and building so far").mbText(.caption)
            }
            figureTile("Finished") {
                Text("\(board.finishedCount)").mbText(.name)
                Text("sold out").mbText(.caption)
            }
        }
        .padding(MB.Space.s)
        .mbCard()
    }

    private func figureTile<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption).lineLimit(1)
            content()
        }
        .padding(MB.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbWell()
    }

    private func start() {
        let size = sizes[sizeIndex].factor
        let fin = financed
        switch store.act({ $0.startDevelopment(companyID: company.id, size: size, financed: fin) }) {
        case .started?: store.show("Project started. Zoning takes about six months.", tone: "good"); showStart = false
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("Not enough cash in the company.", tone: "warn")
        case .loanRefused?: MBHaptics.play(.refuse); store.show("The bank will not lend that much. Try a smaller project or fund it with equity.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("The company must be open to start a project.", tone: "warn")
        }
    }

    private var startSheet: some View {
        let size = sizes[sizeIndex].factor
        let cashNow: String = quote.map { store.money($0.cashNow, in: company) } ?? ""
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBSegmented(selection: $sizeIndex, items: [0, 1, 2], title: { sizes[$0].name }, style: .tabs, label: "Size")
            HStack {
                Text("Construction loan (up to 70% of the building)").mbText(.caption, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: $financed, label: "Construction loan")
            }
            if let q = quote {
                MBRow(title: "Land") { Text(store.short(q.land, in: company)).mbText(.caption, color: MB.ink) }
                MBRow(title: "Building") { Text(store.short(q.build, in: company)).mbText(.caption, color: MB.ink) }
                MBRow(title: "Units") { Text("\(q.units) at about \(store.short(q.unitPrice, in: company))").mbText(.caption, color: MB.ink) }
                MBRow(title: "Cash needed now") { Text(store.money(q.cashNow, in: company)).mbText(.caption, color: MB.ink) }
                if q.financed { MBRow(title: "Loan") { Text(store.short(q.loanAmount, in: company)).mbText(.caption, color: MB.ink) } }
                MBRow(title: "Brings in, if all sold") { Text(store.short(q.expectedRevenue, in: company)).mbText(.caption, color: MB.ink) }
            }
            Text("Zoning takes about six months and can be refused.").mbText(.caption, color: MB.caution)
            Text("Building takes about 16 months and costs can overrun.").mbText(.caption, color: MB.caution)
            Text("The first income arrives roughly two years after you start, so keep cash for the wait.").mbText(.caption, color: MB.caution)
        }
        .task(id: DevQuoteInput(size: size, financed: financed)) {
            quote = store.engine?.developmentQuote(companyID: company.id, size: size, financed: financed)
        }
        .mbSheetFooter {
            MBHoldButton(title: "Hold to buy the land · \(cashNow)", doneTitle: "Started", tone: .gold, duration: 1.1) { start() }
        }
    }

    private func stageText(_ p: ProjectBoard.DevelopmentRow) -> String {
        switch p.stage {
        case "zoning": return "Zoning · \(p.weeksLeft) wk left"
        case "build": return "Building · \(p.weeksLeft) wk left" + (p.delayWeeks > 0 ? " · held up" : "")
        case "sell": return "Selling"
        default: return "Done"
        }
    }

    private func stageDone(_ p: ProjectBoard.DevelopmentRow) -> Double {
        switch p.stage {
        case "zoning": return 0
        case "build": return 1.0 / 3
        case "sell": return 2.0 / 3
        default: return 1
        }
    }

    private func projectCard(_ p: ProjectBoard.DevelopmentRow) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(p.name).mbText(.name).lineLimit(1)
                    Text(stageText(p)).mbText(.caption, color: p.delayWeeks > 0 ? MB.caution : MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                MBRingGauge(value: stageDone(p), label: "Stage", tone: .brass, size: .s44, style: .segments(3)).mbGaugeSettle(stageDone(p))
                MBRingGauge(value: p.units > 0 ? Double(p.sold) / Double(p.units) : 0, label: "\(p.sold) of \(p.units) sold", tone: .gain, size: .s44)
                    .mbGaugeSettle(Double(p.sold))
            }
            Text("land \(store.short(p.land, in: company)) · build \(store.short(p.build, in: company))").mbText(.caption)
            if p.loanBalance > 0 {
                Text("Construction loan \(store.short(p.loanBalance, in: company)), repaid from 70% of each sale").mbText(.caption)
            }
            HStack(spacing: MB.Space.s) {
                Text("Price per unit \(store.short(p.unitPrice * p.priceMultiplier, in: company))").mbText(.caption)
                Spacer(minLength: MB.Space.s)
                ForEach([0.9, 1.0, 1.1], id: \.self) { (m: Double) in
                    MBChip(title: m == 0.9 ? "−10%" : m == 1.0 ? "Standard" : "+10%", isSelected: abs(p.priceMultiplier - m) < 0.001) {
                        if store.act({ $0.setDevelopmentPrice(companyID: company.id, projectID: p.id, multiplier: m) }) != nil {
                            store.saved("unit price \(m == 1.0 ? "standard" : m < 1 ? "10% lower" : "10% higher")")
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }
}
