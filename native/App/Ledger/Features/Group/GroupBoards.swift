import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct BoardAgendaSummary: ScreenSummary {
    struct KeyedJob: Equatable, Identifiable, Sendable {
        var key: String
        var job: ManagerModel.FollowUp
        var id: String { key + ":\(job.id)" }
    }

    var points: [ManagerModel.BoardDecision]
    var jobs: [KeyedJob]
    var agendaCount: Int

    static func make(_ e: GameEngine, keys: [String]) -> BoardAgendaSummary {
        let list: [ManagerModel.BoardDecision] = keys.flatMap { (k: String) -> [ManagerModel.BoardDecision] in e.boardDecisionList(key: k) }
        let sorted: [ManagerModel.BoardDecision] = list.filter { $0.recommends } + list.filter { !$0.recommends }
        let jobs: [KeyedJob] = keys.flatMap { (k: String) -> [KeyedJob] in
            e.boardFollowUps(key: k).filter { $0.status.isEmpty }.map { (f: ManagerModel.FollowUp) -> KeyedJob in KeyedJob(key: k, job: f) }
        }
        return BoardAgendaSummary(points: sorted, jobs: jobs, agendaCount: e.boardMeetingAgenda(keys: keys).count)
    }
}

struct BoardDecisions: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var keys: [String]
    @Binding var meetingOpen: Bool

    var body: some View {
        if let s = store.summary("boardAgenda." + keys.joined(separator: ","), { (e: GameEngine) -> BoardAgendaSummary in BoardAgendaSummary.make(e, keys: keys) }) {
            let n: Int = s.points.count
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.s) {
                    Text("To decide").mbText(.cardTitle, color: MB.ink)
                    if n > 0 { MBBadge(count: n) }
                }
                .accessibilityElement(children: .combine)
                if n == 0 {
                    Text("Nothing waits for the board.").mbText(.caption, color: MB.inkSoft)
                }
                ForEach(s.points) { (d: ManagerModel.BoardDecision) in decisionCard(d) }
                callMeeting(s.agendaCount)
                if !s.jobs.isEmpty { followUps(s.jobs) }
            }
        }
    }

    @ViewBuilder private func callMeeting(_ count: Int) -> some View {
        if count > 0 {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Call a board meeting").mbText(.cardTitle, color: MB.ink)
                Text("\(count) \(count == 1 ? "question" : "questions"), voted by shares.")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Button("Call the meeting") { meetingOpen = true }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("board-call-meeting")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func decisionCard(_ d: ManagerModel.BoardDecision) -> some View {
        let co: Company? = engine.state.company(d.companyID)
        let rate: Double = co.map { engine.currency(for: $0).rate } ?? engine.homeCurrency.rate
        let cur: Currency = co.map { engine.currency(for: $0) } ?? engine.homeCurrency
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(d.title).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            if !d.advisor.isEmpty { Text(d.advisor).mbText(.caption, color: MB.inkFaint) }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                detailLine("If it passes", d.effect)
                BoardLine(label: "Cost now") {
                    if d.cost > 0 {
                        MBMoney(amount: d.cost * rate, currency: cur, role: .smallFigure, kind: .cost)
                    } else {
                        Text("Nothing").mbText(.caption, color: MB.inkSoft)
                    }
                }
                detailLine("Risk", d.risk)
            }
            Text("Put to the vote at the next meeting.").mbText(.caption, color: MB.inkFaint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    @ViewBuilder private func detailLine(_ label: String, _ value: String) -> some View {
        if !value.isEmpty {
            BoardLine(label: label) {
                Text(value).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func followUps(_ jobs: [BoardAgendaSummary.KeyedJob]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                Text("Follow-up jobs").mbText(.cardTitle, color: MB.ink)
                MBBadge(count: jobs.count)
            }
            VStack(spacing: 0) {
                ForEach(jobs) { (j: BoardAgendaSummary.KeyedJob) in
                    MBRow(title: j.job.text, subtitle: j.job.assignee + " \u{00B7} lapses " + GameCalendar.dateString(week: j.job.due), trailing: {
                        Button("Mark done") { complete(j) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    })
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            }
            .mbCard()
        }
    }

    private func complete(_ j: BoardAgendaSummary.KeyedJob) {
        let k: String = j.key
        let id: Int = j.job.id
        withAnimation(MBMotion.exit) {
            _ = store.act { $0.completeBoardFollowUp(key: k, id: id) }
        }
        MBHaptics.play(.stamp)
        MBSound.play(.stamp)
        store.show("Done: " + j.job.text, tone: "good")
    }
}

struct BoardLine<Value: View>: View {
    let label: String
    @ViewBuilder let value: () -> Value
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: MB.Space.s))
        layout {
            Text(label).mbText(.caption, color: MB.inkFaint).frame(width: type.isAccessibilitySize ? nil : 92, alignment: .leading)
            value()
        }
    }
}
