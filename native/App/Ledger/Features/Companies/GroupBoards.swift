import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct BoardLinkRow: View {
    var engine: GameEngine
    var key: String

    var body: some View {
        let waiting: Int = engine.boardOpenDecisions(key: key)
        let jobs: Int = engine.boardFollowUps(key: key).filter { $0.status.isEmpty }.count
        let kind: String = key.hasPrefix("ch:") ? "Chain board" : "Company board"
        let sub: String = kind + (waiting > 0 ? " \u{00B7} \(waiting) to decide" : "") + (jobs > 0 ? " \u{00B7} \(jobs) follow-up \(jobs == 1 ? "job" : "jobs")" : "")
        MBRow(title: engine.boardName(key: key), subtitle: sub, chevron: true, leading: {
            MBIconView(.boardTable, size: MB.Icon.m, color: MB.brass)
                .frame(width: 36, height: 36)
                .mbWell(radius: 18)
        }, trailing: {
            if waiting > 0 { MBBadge(count: waiting) }
        })
    }
}

struct BoardView: View {
    @Environment(GameStore.self) var store
    var key: String

    var body: some View {
        if let engine = store.engine {
            let companies: [Company] = ManagerModel.boardCompanies(engine.state, key: key)
            if companies.isEmpty {
                MBEmptyState(drawing: .glyph(.emptyBoardroom), title: "This board no longer meets.")
                    .accessibilityIdentifier("empty-boardroom")
                    .mbScreen(title: "Board", showsBack: true)
            } else {
                MBScroll {
                    BoardroomContent(engine: engine, key: key, keys: [key], companies: Array(companies.prefix(1)))
                }
                .mbScreen(title: "Board of " + engine.boardName(key: key),
                          subtitle: key.hasPrefix("ch:") ? "\(companies.count) \(companies.count == 1 ? "location" : "locations")" : "Board of the company",
                          showsBack: true)
            }
        } else {
            MBEmptyState(drawing: .glyph(.emptyBoardroom), title: "This board no longer meets.")
                .accessibilityIdentifier("empty-boardroom")
                .mbScreen(title: "Board", showsBack: true)
        }
    }
}

struct BoardAgendaSummary: ScreenSummary {
    struct EmergencyLine: Equatable, Identifiable, Sendable {
        var key: String
        var meeting: ManagerModel.BoardMeeting
        var id: String { key + ":\(meeting.id)" }
    }

    struct KeyedJob: Equatable, Identifiable, Sendable {
        var key: String
        var job: ManagerModel.FollowUp
        var id: String { key + ":\(job.id)" }
    }

    var points: [ManagerModel.BoardDecision]
    var emergencies: [EmergencyLine]
    var jobs: [KeyedJob]
    var agendaCount: Int

    static func make(_ e: GameEngine, keys: [String]) -> BoardAgendaSummary {
        let list: [ManagerModel.BoardDecision] = keys.flatMap { (k: String) -> [ManagerModel.BoardDecision] in e.boardDecisionList(key: k) }
        let sorted: [ManagerModel.BoardDecision] = list.filter { $0.recommends } + list.filter { !$0.recommends }
        let emergencies: [EmergencyLine] = keys.flatMap { (k: String) -> [EmergencyLine] in
            e.boardMeetings(key: k).filter { $0.isOpen && $0.isEmergency }.map { (m: ManagerModel.BoardMeeting) -> EmergencyLine in EmergencyLine(key: k, meeting: m) }
        }
        let jobs: [KeyedJob] = keys.flatMap { (k: String) -> [KeyedJob] in
            e.boardFollowUps(key: k).filter { $0.status.isEmpty }.map { (f: ManagerModel.FollowUp) -> KeyedJob in KeyedJob(key: k, job: f) }
        }
        return BoardAgendaSummary(points: sorted, emergencies: emergencies, jobs: jobs, agendaCount: e.boardMeetingAgenda(keys: keys).count)
    }
}

struct BoardDecisions: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var keys: [String]
    @Binding var meetingOpen: Bool
    @State private var pending: PendingAction?

    var body: some View {
        if let s = store.summary("boardAgenda." + keys.joined(separator: ","), { (e: GameEngine) -> BoardAgendaSummary in BoardAgendaSummary.make(e, keys: keys) }) {
            let n: Int = s.points.count + s.emergencies.count
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.s) {
                    Text("To decide").mbText(.cardTitle, color: MB.ink)
                    if n > 0 { MBBadge(count: n) }
                }
                .accessibilityElement(children: .combine)
                if n == 0 {
                    Text("Nothing waits for the board.").mbText(.caption, color: MB.inkSoft)
                }
                ForEach(s.emergencies) { (line: BoardAgendaSummary.EmergencyLine) in emergency(line) }
                ForEach(s.points) { (d: ManagerModel.BoardDecision) in decisionCard(d) }
                callMeeting(s.agendaCount)
                if !s.jobs.isEmpty { followUps(s.jobs) }
            }
            .mbConfirm($pending)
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
            Text(d.title.tidyMoney).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            if !d.advisor.isEmpty { Text(d.advisor).mbText(.caption, color: MB.inkFaint).lineLimit(1) }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                detailLine("If it passes", d.effect.tidyMoney)
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text("Cost now").mbText(.caption, color: MB.inkFaint).frame(width: 92, alignment: .leading)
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
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(label).mbText(.caption, color: MB.inkFaint).frame(width: 92, alignment: .leading)
                Text(value).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func emergency(_ line: BoardAgendaSummary.EmergencyLine) -> some View {
        let m: ManagerModel.BoardMeeting = line.meeting
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                MBIconView(.warning, size: MB.Icon.m, color: MB.caution)
                    .frame(width: 36, height: 36)
                    .mbWell(radius: 18)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(m.title.tidyMoney).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text(GameCalendar.dateString(week: m.week)).mbText(.caption, color: MB.inkSoft)
                    if !m.why.isEmpty { Text(m.why.tidyMoney).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                }
            }
            HStack(spacing: MB.Space.s) {
                ForEach(Array(m.options.enumerated()), id: \.offset) { (choice: (offset: Int, element: String)) in
                    MBChip(title: choice.element) { pick(line, choice.offset, choice.element) }
                        .accessibilityIdentifier("board-emergency-\(choice.offset)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, MB.Space.s)
        .overlay(alignment: .leading) {
            Rectangle().fill(MB.caution).frame(width: 2)
        }
        .mbCard()
    }

    private func pick(_ line: BoardAgendaSummary.EmergencyLine, _ i: Int, _ o: String) {
        let k: String = line.key
        let meetingID: Int = line.meeting.id
        let message: String = "Decide: \(o)?"
        pending = PendingAction(title: message, message: message, button: "Hold to decide", destructive: true) {
            let r: String? = store.act { $0.pickEmergency(key: k, meetingID: meetingID, option: i) } ?? nil
            let said: String = r == "hire" ? "Decided. Pick a new manager in the company's Team." : "Decided: \(o)."
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
            store.show(said, tone: "good")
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
                    MBRow(title: j.job.text.tidyMoney, subtitle: j.job.assignee + " \u{00B7} lapses " + GameCalendar.dateString(week: j.job.due), trailing: {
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
        store.show("Done: " + j.job.text.tidyMoney, tone: "good")
    }
}
