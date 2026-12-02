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

    var title: String
    var subtitle: String
    var figures: [TimelineFigure]
    var progress: Double?
    var delayed: Bool
    var blocking: String?
    var stages: [Stage]
    var ifLate: String
    var atStake: (label: String, value: String)?

    static func == (a: TimelineSummary, b: TimelineSummary) -> Bool {
        a.title == b.title && a.subtitle == b.subtitle && a.figures == b.figures && a.progress == b.progress && a.delayed == b.delayed
            && a.blocking == b.blocking && a.stages == b.stages && a.ifLate == b.ifLate
            && a.atStake?.label == b.atStake?.label && a.atStake?.value == b.atStake?.value
    }

    @MainActor
    static func make(_ e: GameEngine, lineID: String) -> TimelineSummary? {
        guard let l = e.projectTimelines().first(where: { $0.id == lineID }), let co = e.state.company(l.companyID) else { return nil }
        let now = e.state.week
        let currency = e.currency(for: co)
        let short: (Double) -> String = { (v: Double) -> String in currency.short(v).tidyMoney }
        var figures: [TimelineFigure] = [TimelineFigure(label: l.kind == .development ? "Expected sales" : l.kind == .tender || l.kind == .bid ? "Worth" : "Contract", value: short(l.value))]
        if let c = l.costSoFar {
            figures.append(TimelineFigure(label: l.kind == .bid ? "Bid cost" : "Cost so far", value: short(c),
                                   sub: l.costBudget.map { l.kind == .bid ? "" : "of about \(short($0))" } ?? ""))
        } else if let r = l.receivedSoFar {
            figures.append(TimelineFigure(label: "Paid so far", value: short(r), sub: l.value > 0 ? "\(Int(saturating: (r / l.value * 100).rounded()))% of the contract" : ""))
        } else if let b = l.costBudget {
            figures.append(TimelineFigure(label: "Cost to bid", value: short(b)))
        }
        let soon = l.dueWeek.map { $0 - now <= 2 } ?? false
        figures.append(TimelineFigure(label: "Next date", value: l.dueWeek.map { GameCalendar.dateString(week: $0) } ?? "None set",
                               sub: l.dueWeek.map { dueText($0, now: now) } ?? "no fixed date", soon: soon))
        let stages: [Stage] = l.stages.enumerated().map { (n: Int, s: ProjectTimeline.Stage) -> Stage in
            let state: StageState = s.state == .done ? .done : s.state == .current ? .current : .upcoming
            return Stage(id: n, name: s.name, detail: s.detail.tidyMoney, state: state,
                         dateText: s.week.map { GameCalendar.dateString(week: $0) },
                         dueText: s.week.flatMap { s.state == .done ? nil : dueText($0, now: now) })
        }
        let stake: (label: String, value: String)? = l.atStake.flatMap { $0 > 0 ? (label: l.atStakeLabel, value: short($0)) : nil }
        return TimelineSummary(title: l.title.tidyMoney, subtitle: "\(l.companyName) · \(kindWord(l.kind)) · \(l.subtitle)", figures: figures,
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
                LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.s), GridItem(.flexible(), spacing: MB.Space.s)], spacing: MB.Space.s) {
                    ForEach(s.figures) { (f: TimelineFigure) in
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(f.label).mbText(.caption).lineLimit(1)
                            Text(f.value).mbText(.name, color: f.soon ? MB.caution : MB.ink).lineLimit(1).minimumScaleFactor(0.8)
                            if !f.sub.isEmpty { Text(f.sub).mbText(.caption).lineLimit(1) }
                        }
                        .padding(MB.Space.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .mbWell()
                    }
                }
                if let p = s.progress {
                    MBRingGauge(value: p, label: "Progress", tone: s.delayed ? .caution : .gain, size: .s96)
                        .mbGaugeSettle(p)
                        .frame(maxWidth: .infinity)
                }
                if let b = s.blocking {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        Text("What is in the way").mbText(.cardTitle)
                        Text(b).mbText(.body, color: s.delayed ? MB.caution : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mbCard()
                }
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
            } else {
                VStack(spacing: MB.Space.s) {
                    MBEmptyState(drawing: .nothingFound, title: "This project is finished or has been decided.", action: nil)
                    Text("Finished work is counted in the company's Projects section.").mbText(.caption)
                }
            }
        }
        .mbScreen(title: found?.title ?? "Project", subtitle: found?.subtitle ?? "")
    }
}

private struct RailDraw: View {
    var color: Color
    @Environment(\.mbMotion) private var motion
    @State private var drawn = false

    var body: some View {
        Rectangle()
            .fill(color)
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
            Rectangle().fill(MB.hair).frame(width: MB.Stroke.rim)
        }
    }

    @ViewBuilder private func node(_ state: TimelineSummary.StageState) -> some View {
        switch state {
        case .done:
            Circle().fill(MB.brassHi).frame(width: 12, height: 12)
                .overlay { MBIconView(.check, size: 8, color: MB.brassInk) }
        case .current:
            Circle().strokeBorder(MB.brassHi, lineWidth: MB.Stroke.rim).frame(width: 14, height: 14).mbLiveDot()
        case .upcoming:
            Circle().strokeBorder(MB.hairStrong, lineWidth: MB.Stroke.rim).frame(width: 10, height: 10)
        }
    }
}
