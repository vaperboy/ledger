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

    struct Trailing: Equatable, Sendable {
        var value: String
        var label: String
    }

    struct PastLine: Equatable, Identifiable, Sendable {
        var id: String
        var title: String
        var detail: String
        var month: String
        var carried: Bool
    }

    var points: [ManagerModel.BoardDecision]
    var proposals: [ManagerModel.BoardDecision]
    var figures: [String: Trailing]
    var past: [PastLine]
    var jobs: [KeyedJob]
    var agendaCount: Int

    static func trailing(_ e: GameEngine, _ d: ManagerModel.BoardDecision) -> Trailing {
        let cur: Currency = e.state.company(d.companyID).map { (c: Company) -> Currency in e.currency(for: c) } ?? e.homeCurrency
        let outlook: ManagerModel.BoardOutlook = e.boardOutlook(d)
        if let mine = outlook.yourShare, mine > 0 { return Trailing(value: cur.amount(mine), label: "to you") }
        if d.cost > 0 { return Trailing(value: cur.amount(d.cost), label: "now") }
        if let monthly = outlook.monthlyGain { return Trailing(value: cur.change(monthly, compact: true), label: "a month") }
        return Trailing(value: cur.amount(0), label: "to pay")
    }

    static func detail(carried: Bool, yesShare: Double, voters: Int) -> String {
        if voters == 0 { return carried ? "You said yes" : "You said no" }
        if carried && yesShare >= 99.5 { return "All said yes" }
        let share: String = Figures.percentPoints(yesShare, decimals: 0)
        return carried ? "Passed, \(share) for" : "Voted down, \(share) for"
    }

    static func make(_ e: GameEngine, keys: [String]) -> BoardAgendaSummary {
        let list: [ManagerModel.BoardDecision] = keys.flatMap { (k: String) -> [ManagerModel.BoardDecision] in e.boardDecisionList(key: k) }
        let sorted: [ManagerModel.BoardDecision] = list.filter { $0.recommends } + list.filter { !$0.recommends }
        let jobs: [KeyedJob] = keys.flatMap { (k: String) -> [KeyedJob] in
            e.boardFollowUps(key: k).filter { $0.status.isEmpty }.map { (f: ManagerModel.FollowUp) -> KeyedJob in KeyedJob(key: k, job: f) }
        }
        let agenda: [ManagerModel.BoardDecision] = e.boardMeetingAgenda(keys: keys)
        let raised: Set<String> = Set(sorted.map { (d: ManagerModel.BoardDecision) -> String in d.id })
        let proposals: [ManagerModel.BoardDecision] = agenda.filter { (d: ManagerModel.BoardDecision) -> Bool in !raised.contains(d.id) }
        var figures: [String: Trailing] = [:]
        for d in sorted + proposals { figures[d.id] = trailing(e, d) }
        let past: [PastLine] = keys.flatMap { (k: String) -> [PastLine] in
            e.boardDecided(key: k).map { (x: ManagerModel.Decided) -> PastLine in
                PastLine(id: k + ":\(x.id)", title: x.title, detail: detail(carried: x.carried, yesShare: x.yesShare, voters: x.voters),
                         month: GameCalendar.monthString(week: x.week), carried: x.carried)
            }
        }
        return BoardAgendaSummary(points: sorted, proposals: proposals, figures: figures, past: past, jobs: jobs, agendaCount: agenda.count)
    }
}

struct BoardDecisions<Middle: View>: View {
    enum Part { case all, past, more }

    @Environment(GameStore.self) var store
    var keys: [String]
    var tableKey: String
    @Binding var meetingOpen: Bool
    var part: Part = .all
    @ViewBuilder var middle: () -> Middle
    @State private var open: Set<String> = []
    @State private var showsTable = false

    var body: some View {
        if let s = store.summary("boardAgenda." + keys.joined(separator: ","), { (e: GameEngine) -> BoardAgendaSummary in BoardAgendaSummary.make(e, keys: keys) }) {
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                if part == .all {
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        header("To decide", s.points.isEmpty ? "" : "\(s.points.count) waiting")
                        if s.points.isEmpty {
                            Text("Nothing waits for the board.").mbText(.caption, color: MB.inkSoft)
                        }
                        rows(s.points, s.figures, raised: true)
                    }
                    middle()
                }
                if part != .more && !s.past.isEmpty { decided(s.past) }
                if part != .past {
                    if !s.proposals.isEmpty {
                        VStack(alignment: .leading, spacing: MB.Space.xs) {
                            header("You can put to the vote", "")
                            rows(s.proposals, s.figures, raised: false)
                        }
                    }
                    if !s.jobs.isEmpty { followUps(s.jobs) }
                    if !tableKey.isEmpty { table }
                    if s.agendaCount > 0 { callMeeting(s.agendaCount) }
                }
            }
        }
    }

    private func header(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(title).mbText(.cardTitle, color: MB.ink)
            Spacer(minLength: MB.Space.s)
            if !detail.isEmpty { Text(detail).mbText(.caption, color: MB.inkSoft) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private static func icon(_ kind: String) -> MBIcon {
        switch kind {
        case "dividend", "payout": return .coinOut
        case "space": return .home
        case "eq": return .wrench
        case "ceo": return .person
        case "close": return .lock
        default: return .ballotBox
        }
    }

    private func rows(_ points: [ManagerModel.BoardDecision], _ figures: [String: BoardAgendaSummary.Trailing], raised: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(points.enumerated()), id: \.element.id) { (n: Int, d: ManagerModel.BoardDecision) in
                if n > 0 { MBHairline() }
                row(d, figures[d.id], raised: raised)
            }
        }
    }

    private func row(_ d: ManagerModel.BoardDecision, _ figure: BoardAgendaSummary.Trailing?, raised: Bool) -> some View {
        let shown: Bool = open.contains(d.id)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button {
                MBHaptics.play(.select)
                withAnimation(MBMotion.enter) { if shown { open.remove(d.id) } else { open.insert(d.id) } }
            } label: {
                MBRow(title: d.title, subtitle: raised ? "Asked by " + d.advisor : "Put forward by you",
                      leading: { MBIconView(Self.icon(d.kind), size: MB.Icon.m, color: MB.brass) },
                      trailing: {
                    if let figure {
                        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                            Text(figure.value).mbText(.rowFigure, color: MB.ink).lineLimit(1)
                            Text(figure.label).mbText(.caption, color: MB.inkSoft)
                        }
                    }
                })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityValue(shown ? "Details shown" : "")
            if shown {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    detailLine("If it passes", d.effect)
                    detailLine("Why", d.reason)
                    detailLine("Risk", d.risk)
                }
                .padding(.bottom, MB.Space.s)
            }
        }
    }

    @ViewBuilder private func detailLine(_ label: String, _ value: String) -> some View {
        if !value.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(label).mbText(.caption, color: MB.inkFaint)
                Text(value).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func decided(_ past: [BoardAgendaSummary.PastLine]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            header("Decided before", "")
            ForEach(past) { (p: BoardAgendaSummary.PastLine) in
                MBRow(title: p.title, subtitle: p.detail,
                      leading: { MBIconView(p.carried ? .check : .close, size: MB.Icon.m, color: MB.brass) },
                      trailing: { Text(p.month).mbText(.rowFigure, color: MB.ink) })
            }
        }
    }

    private var table: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button {
                MBHaptics.play(.select)
                withAnimation(MBMotion.enter) { showsTable.toggle() }
            } label: {
                MBRow(title: "Who sits at the table", chevron: true,
                      leading: { MBIconView(.boardTable, size: MB.Icon.m, color: MB.brass) },
                      trailing: { EmptyView() })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityValue(showsTable ? "Shown" : "Hidden")
            .accessibilityIdentifier("boardroom-table")
            if showsTable { BoardTable(key: tableKey) }
        }
    }

    private func callMeeting(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("\(count) \(count == 1 ? "question" : "questions"), voted by shares.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button { meetingOpen = true } label: { Text("Call a meeting").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("board-call-meeting")
        }
    }

    private func followUps(_ jobs: [BoardAgendaSummary.KeyedJob]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            header("Follow-up jobs", "\(jobs.count)")
            VStack(spacing: 0) {
                ForEach(jobs) { (j: BoardAgendaSummary.KeyedJob) in
                    MBRow(title: j.job.text, subtitle: j.job.assignee + " \u{00B7} lapses " + GameCalendar.dateString(week: j.job.due), leading: { EmptyView() }, trailing: {
                        Button("Mark done") { complete(j) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    })
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            }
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
