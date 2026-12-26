import Countries
import SwiftUI
import GameCore
import Businesses
import Simulation

func kindWord(_ k: ProjectTimeline.Kind) -> String {
    switch k {
    case .job: return "Job"
    case .event: return "Event"
    case .tender: return "Tender to bid"
    case .bid: return "Bid sent"
    case .development: return "Development"
    }
}

func dueText(_ week: Int, now: Int) -> String {
    let left = week - now
    return left <= 0 ? "due" : left == 1 ? "1 wk" : "\(left) wk"
}

struct TimelineFigure: Equatable, Sendable, Identifiable {
    var label: String
    var value: String
    var sub: String = ""
    var soon: Bool = false
    var id: String { label }
}

struct TimelineSummary: ScreenSummary {
    enum StageState: Sendable { case done, current, upcoming }
    struct Stage: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var detail: String
        var state: StageState
        var dateText: String?
        var dueText: String?
    }

    struct Development: Equatable, Sendable {
        var projectID: Int
        var tradeID: String
        var step: Int
        var units: Int
        var sold: Int
        var unitPrice: String
        var spent: String
        var budget: String
        var keep: String
        var keepGains: Bool
        var sales: String
        var loan: String?
        var loanShare: Double
        var multiplier: Double
    }

    var companyID: Int
    var title: String
    var subtitle: String
    var development: Development?
    var figures: [TimelineFigure]
    var firm: [TimelineFigure] = []
    var progress: Double?
    var delayed: Bool
    var blocking: String?
    var stages: [Stage]
    var ifLate: String
    var atStake: (label: String, value: String)?

    static func == (a: TimelineSummary, b: TimelineSummary) -> Bool {
        a.companyID == b.companyID && a.title == b.title && a.subtitle == b.subtitle && a.development == b.development && a.figures == b.figures && a.firm == b.firm && a.progress == b.progress && a.delayed == b.delayed
            && a.blocking == b.blocking && a.stages == b.stages && a.ifLate == b.ifLate
            && a.atStake?.label == b.atStake?.label && a.atStake?.value == b.atStake?.value
    }

    @MainActor
    static func make(_ e: GameEngine, lineID: String) -> TimelineSummary? {
        guard let l = e.projectTimelines().first(where: { $0.id == lineID }), let co = e.state.company(l.companyID) else { return nil }
        let now = e.state.week
        let currency = e.currency(for: co)
        let short: (Double) -> String = { (v: Double) -> String in currency.compact(v) }
        var figures: [TimelineFigure] = [TimelineFigure(label: l.kind == .development ? "Expected sales" : l.kind == .tender || l.kind == .bid ? "Worth" : "Contract", value: short(l.value))]
        if let c = l.costSoFar {
            figures.append(TimelineFigure(label: l.kind == .bid ? "Bid cost" : "Cost so far", value: short(c),
                                   sub: l.costBudget.map { l.kind == .bid ? "" : "of about \(short($0))" } ?? ""))
        } else if let r = l.receivedSoFar {
            figures.append(TimelineFigure(label: "Paid so far", value: short(r), sub: l.value > 0 ? "\(Figures.percent(r / l.value, decimals: 0)) of the contract" : ""))
        } else if let b = l.costBudget {
            figures.append(TimelineFigure(label: "Cost to bid", value: short(b)))
        }
        let soon = l.dueWeek.map { $0 - now <= 2 } ?? false
        figures.append(TimelineFigure(label: "Next date", value: l.dueWeek.map { GameCalendar.dateString(week: $0) } ?? "None set",
                               sub: l.dueWeek.map { dueText($0, now: now) } ?? "no fixed date", soon: soon))
        var firm: [TimelineFigure] = []
        var development: Development?
        if l.kind == .job || l.kind == .event, let board = e.projectBoard(companyID: co.id),
           let row = (board.jobs + board.queuedJobs).first(where: { (r: ProjectBoard.JobRow) -> Bool in "j\(co.id)-\(r.id)" == lineID }) {
            figures.append(TimelineFigure(label: "Margin before pay", value: Figures.percent(row.margin, decimals: 0), sub: row.isPublic ? "public client" : ""))
            figures.append(TimelineFigure(label: "Hours", value: "\(Int(saturating: row.hoursDone.rounded())) of \(Int(saturating: row.hours.rounded())) h",
                                          sub: "quoted \(Int(saturating: row.quotedHours.rounded())) h"))
            let ahead: String = board.weeksBooked < 0.2 ? "0" : board.weeksBooked.oneDecimal
            firm = [TimelineFigure(label: "Still to be paid", value: short(board.outstandingPayments)),
                    TimelineFigure(label: "Hours booked", value: "\(Int(saturating: board.bookedHours.rounded())) of \(Int(saturating: board.hoursPerWeek.rounded())) h a week, \(ahead) wk ahead"),
                    TimelineFigure(label: "Requests taken in the last 7 days", value: "\(board.lastWeekTaken) of \(board.lastWeekRequests)")]
        }
        if l.kind == .development, let board = e.projectBoard(companyID: co.id),
           let row = board.developments.first(where: { (r: ProjectBoard.DevelopmentRow) -> Bool in "d\(co.id)-\(r.id)" == lineID }),
           let o = e.developmentOutlook(companyID: co.id, projectID: row.id) {
            development = Development(projectID: row.id, tradeID: co.type, step: row.stage == "zoning" ? 1 : row.stage == "build" ? 2 : 3,
                                      units: row.units, sold: row.sold, unitPrice: short(row.unitPrice * row.priceMultiplier), spent: short(o.spent),
                                      budget: short(o.expectedCost), keep: (o.expectedKeep >= 0 ? "+" : "") + short(o.expectedKeep), keepGains: o.expectedKeep >= 0,
                                      sales: short(o.expectedSales), loan: o.loanBalance > 0 ? short(o.loanBalance) : nil,
                                      loanShare: o.loanStart > 0 ? min(1, o.loanBalance / o.loanStart) : 0, multiplier: row.priceMultiplier)
        }
        let stages: [Stage] = l.stages.enumerated().map { (n: Int, s: ProjectTimeline.Stage) -> Stage in
            let state: StageState = s.state == .done ? .done : s.state == .current ? .current : .upcoming
            return Stage(id: n, name: s.name, detail: s.detail, state: state,
                         dateText: s.week.map { GameCalendar.dateString(week: $0) },
                         dueText: s.week.flatMap { s.state == .done ? nil : dueText($0, now: now) })
        }
        let stake: (label: String, value: String)? = l.atStake.flatMap { $0 > 0 ? (label: l.atStakeLabel, value: short($0)) : nil }
        return TimelineSummary(companyID: co.id, title: l.title, subtitle: "\(l.companyName) · \(kindWord(l.kind)) · \(l.subtitle)",
                               development: development, figures: figures, firm: firm,
                               progress: l.progress, delayed: l.delayed, blocking: l.blocking, stages: stages, ifLate: l.ifLate, atStake: stake)
    }
}

struct ProjectTimelineDetail: View {
    @Environment(GameStore.self) var store
    var lineID: String

    var body: some View {
        let id = lineID
        let found = store.summary("timeline.\(id)") { (e: GameEngine) -> TimelineSummary? in TimelineSummary.make(e, lineID: id) } ?? nil
        MBScroll {
            if let s = found {
                if let d = s.development {
                    DevelopmentPanel(companyID: s.companyID, title: s.title, ready: s.figures.first { $0.label == "Next date" }, development: d) {
                        milestones(s)
                    }
                    blocking(s)
                } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.s), GridItem(.flexible(), spacing: MB.Space.s)], spacing: MB.Space.s) {
                    ForEach(s.figures) { (f: TimelineFigure) in
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(f.label).mbText(.caption)
                            Text(f.value).mbText(.name, color: f.soon ? MB.caution : MB.ink)
                            if !f.sub.isEmpty { Text(f.sub).mbText(.caption) }
                        }
                        .padding(MB.Space.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .mbFixedWell()
                    }
                }
                if let p = s.progress {
                    MBRingGauge(value: p, label: "Progress", tone: s.delayed ? .caution : .gain, size: .s96)
                        .mbGaugeSettle(p)
                        .frame(maxWidth: .infinity)
                }
                }
                if s.development == nil {
                    blocking(s)
                    milestones(s)
                    firm(s)
                }
            } else {
                VStack(spacing: MB.Space.s) {
                    MBEmptyState.nothingFound(title: "This job or development is finished or has been decided.", action: nil)
                    Text("Finished work is counted under the company's Sales, in Jobs or Developments.").mbText(.caption)
                }
            }
        }
        .mbScreen(title: found?.development != nil ? "Development" : found?.title ?? "Work", subtitle: found?.subtitle ?? "")
        .modifier(CompanyColours(companyID: found?.companyID ?? -1))
    }

    @ViewBuilder private func blocking(_ s: TimelineSummary) -> some View {
        if let b = s.blocking {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("What is in the way").mbText(.cardTitle)
                Text(b).mbText(.body, color: s.delayed ? MB.caution : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    @ViewBuilder private func milestones(_ s: TimelineSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Milestones").mbText(.cardTitle)
            MilestoneTrack(stages: s.stages)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("If it runs late").mbText(.cardTitle)
            Text(s.ifLate).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if let a = s.atStake {
                MBRow(title: a.label) { Text(a.value).mbText(.name) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func firm(_ s: TimelineSummary) -> some View {
        if !s.firm.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(s.firm) { (f: TimelineFigure) in
                    MBRow(title: f.label) { Text(f.value).mbText(.caption, color: MB.ink) }
                    MBHairline()
                }
            }
        }
    }
}

private struct DevelopmentPanel<Later: View>: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var title: String
    var ready: TimelineFigure?
    var development: TimelineSummary.Development
    @ViewBuilder var later: () -> Later

    private let steps: [String] = ["Land", "Permit", "Build", "Sell"]

    var body: some View {
        let d: TimelineSummary.Development = development
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBArt(EmpireArt.trade(d.tradeID), contentMode: .fit)
                .frame(maxWidth: .infinity)
                .frame(height: 200)
                .accessibilityHidden(true)
            Text(title).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            HStack(spacing: MB.Space.xs) {
                ForEach(steps.indices, id: \.self) { (i: Int) in
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        MBProgressBar(fraction: i < d.step ? 1 : i == d.step ? 0.5 : 0, height: 6)
                        Text(steps[i]).mbText(.caption, color: i <= d.step ? MB.ink : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(d.step + 1) of 4, \(steps[min(d.step, 3)])")
            ProjectFigureRow(figures: [
                ProjectFigure(value: Figures.counted(d.units, "unit", "units"), label: "\(d.unitPrice) each"),
                ProjectFigure(value: d.spent, label: "spent of about \(d.budget)"),
                ProjectFigure(value: d.keep, label: "expected on \(d.sales) sales")
            ])
            if let ready, ready.value != "None set" {
                MBRow(title: "Ready") { Text("\(ready.value) · \(ready.sub)").mbText(.caption, color: ready.soon ? MB.caution : MB.ink) }
            }
            bar(d.step < 3 ? "Sold before it is ready" : "Sold", "\(d.sold) of \(d.units)", d.units > 0 ? Double(d.sold) / Double(d.units) : 0, tint: MB.brass)
            if let loan = d.loan {
                bar("Bank loan used", loan, d.loanShare, tint: MB.info)
            }
            if let quick = store.engine?.developmentQuickPrice(companyID: companyID, projectID: d.projectID) {
                Button("Sell one now") {
                    if let paid = store.act({ $0.sellDevelopmentUnit(companyID: companyID, projectID: d.projectID) }), paid != nil {
                        store.saved("one unit sold")
                    }
                }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("development-sell-one")
            }
            CityDisclosureRow(title: "Price and steps", identifier: "development-more") { extras(d) }
        }
    }

    @ViewBuilder private func extras(_ d: TimelineSummary.Development) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if d.loan != nil { Text("The loan is repaid from 70% of each sale.").mbText(.caption) }
            if let quick = store.engine?.developmentQuickPrice(companyID: companyID, projectID: d.projectID),
               let company = store.engine?.state.company(companyID), let currency = store.engine?.currency(for: company) {
                Text("A quick buyer pays \(currency.compact(quick)), 10% less. One a week.").mbText(.caption, color: MB.inkSoft)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Price per unit").mbText(.name)
                HStack(spacing: MB.Space.s) {
                    ForEach([0.9, 1.0, 1.1], id: \.self) { (m: Double) in
                        MBChip(title: m == 0.9 ? "−10%" : m == 1.0 ? "Standard" : "+10%", isSelected: abs(d.multiplier - m) < 0.001) {
                            if store.act({ $0.setDevelopmentPrice(companyID: companyID, projectID: d.projectID, multiplier: m) }) != nil {
                                store.saved("unit price \(m == 1.0 ? "standard" : m < 1 ? "10% lower" : "10% higher")")
                            }
                        }
                    }
                }
            }
            later()
        }
    }

    private func bar(_ label: String, _ value: String, _ fraction: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack {
                Text(label).mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text(value).mbText(.rowFigure)
            }
            MBProgressBar(fraction: fraction, tint: tint, height: 8)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct RailDraw: View {
    var color: Color
    @Environment(\.mbMotion) private var motion
    @State private var drawn = false

    var body: some View {
        Rectangle()
            .fill(MBPageInk(color))
            .frame(width: MB.Stroke.rim)
            .scaleEffect(y: motion.reduceMotion || drawn ? 1 : 0, anchor: .top)
            .opacity(motion.reduceMotion && !drawn ? 0 : 1)
            .onAppear { withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.draw) { drawn = true } }
    }
}

private struct MilestoneTrack: View {
    var stages: [TimelineSummary.Stage]

    private func lit(_ i: Int) -> Bool {
        guard stages.indices.contains(i), i > 0 else { return false }
        return stages[i - 1].state == .done && stages[i].state != .upcoming
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(stages) { (s: TimelineSummary.Stage) in
                HStack(alignment: .top, spacing: MB.Space.m) {
                    rail(s)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(s.name).mbText(s.state == .current ? .bodyStrong : .name, color: s.state == .upcoming ? MB.inkSoft : MB.ink)
                        if !s.detail.isEmpty { Text(s.detail).mbText(.caption).fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: MB.Space.s)
                    if let d = s.dateText {
                        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                            Text(d).mbText(.caption)
                            if let due = s.dueText { Text(due).mbText(.caption) }
                        }
                    }
                }
                .padding(.bottom, s.id == stages.count - 1 ? 0 : MB.Space.m)
            }
        }
    }

    private func rail(_ s: TimelineSummary.Stage) -> some View {
        VStack(spacing: 0) {
            Group {
                if s.id > 0 { segment(lit(s.id)) } else { Color.clear }
            }
            .frame(height: 3)
            node(s.state)
                .frame(height: 14)
            Group {
                if s.id < stages.count - 1 { segment(lit(s.id + 1)) } else { Color.clear }
            }
            .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder private func segment(_ gold: Bool) -> some View {
        if gold {
            RailDraw(color: MB.brassHi)
        } else {
            Rectangle().fill(MBPageInk(MB.hair)).frame(width: MB.Stroke.rim)
        }
    }

    @ViewBuilder private func node(_ state: TimelineSummary.StageState) -> some View {
        switch state {
        case .done:
            Circle().fill(MBPageInk(MB.brassHi)).frame(width: 12, height: 12)
                .overlay { MBIconView(.check, size: 8, color: MB.brassInk) }
        case .current:
            Circle().strokeBorder(MBPageInk(MB.brassHi), lineWidth: MB.Stroke.rim).frame(width: 14, height: 14).mbLiveDot()
        case .upcoming:
            Circle().strokeBorder(MBPageInk(MB.hairStrong), lineWidth: MB.Stroke.rim).frame(width: 10, height: 10)
        }
    }
}
