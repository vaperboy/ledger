import SwiftUI
import GameCore
import Countries
import Events
import Simulation

struct JVMeetingSummary: ScreenSummary, Identifiable {
    struct Line: Equatable, Identifiable {
        var id: Int
        var title: String
        var effect: String
        var takesMoneyOut: Bool
        var tally: JVRules.Tally?
        var mine: JVRules.Choice?
        var passes: Bool?
        var outcomeText: String
        var seats: [MBChatVote.Seat]
    }

    var id: Int
    var companyID: Int
    var companyName: String
    var heading: String
    var closes: String
    var counted: String
    var planned: Bool
    var urgent: Bool
    var closed: Bool
    var canVote: Bool
    var pending: Bool
    var closedWeek: Int
    var closesAt: Double
    var lines: [Line]

    static func make(_ e: GameEngine, company co: Company, meeting m: JointVenture.Meeting, names: [String: String]) -> JVMeetingSummary {
        let sealedIDs: [String] = names.keys.sorted { (a: String, b: String) -> Bool in
            a == JointVenture.Member.me ? true : b == JointVenture.Member.me ? false : (names[a] ?? "") < (names[b] ?? "")
        }
        let lines: [Line] = m.items.map { (it: JointVenture.Item) -> Line in
            let sealed: Bool = !m.closed && it.remoteMeeting != nil
            let shown: [String] = sealed ? sealedIDs.filter { $0 == JointVenture.Member.me } : sealedIDs
            let seats: [MBChatVote.Seat] = shown.map { (id: String) -> MBChatVote.Seat in
                let vote: Bool? = it.votes[id] == .yes ? true : it.votes[id] == .no ? false : nil
                return MBChatVote.Seat(face: nil, name: names[id] ?? id, yes: vote)
            }
            let word: String = it.outcome.map { (out: JVRules.Outcome) -> String in out.word + (it.result.isEmpty || !out.passes ? "." : ". " + it.result) } ?? ""
            return Line(id: it.id, title: it.title, effect: it.effect, takesMoneyOut: it.takesMoneyOut,
                        tally: m.closed ? nil : e.jvTally(companyID: co.id, meetingID: m.id, itemID: it.id),
                        mine: it.votes[JointVenture.Member.me], passes: it.outcome?.passes, outcomeText: word, seats: seats)
        }
        return JVMeetingSummary(
            id: m.id, companyID: co.id, companyName: co.name, heading: JVClock.heading(m, company: co.name), closes: JVClock.closes(m),
            counted: m.closed ? "Counted \(GameCalendar.dateString(week: m.closedWeek ?? m.deadline))." : "Vote by \(JVClock.closes(m)). It passes with yes votes from more than half of all shares; a vote not cast counts as an abstention.",
            planned: m.planned, urgent: m.urgent, closed: m.closed, canVote: JVClock.votingOpen(m, week: e.state.week) && !m.items.isEmpty,
            pending: m.items.contains { $0.votes[JointVenture.Member.me] == nil }, closedWeek: m.closedWeek ?? 0, closesAt: m.closesAt ?? 0, lines: lines)
    }
}

struct JVBoardSummary: ScreenSummary {
    var exists: Bool
    var companyName: String
    var live: [JVMeetingSummary]
    var history: [JVMeetingSummary]
    var canCall: Bool
    var next: Date
    var waitingUpcoming: Int
    var waitingUrgent: Int

    static func make(_ e: GameEngine, companyID: Int) -> JVBoardSummary {
        guard let co = e.state.company(companyID), let st = e.jointVenture(companyID: companyID) else {
            return JVBoardSummary(exists: false, companyName: "", live: [], history: [], canCall: false, next: Date(timeIntervalSince1970: 0), waitingUpcoming: 0, waitingUrgent: 0)
        }
        let names: [String: String] = Dictionary(uniqueKeysWithValues: e.jvStakes(companyID: companyID).map { ($0.id, $0.isYou ? "You" : $0.name) })
        let open: [JointVenture.Meeting] = st.meetings.filter { !$0.closed }.sorted { ($0.closesAt ?? 0) < ($1.closesAt ?? 0) }
        let shut: [JointVenture.Meeting] = st.meetings.filter { $0.closed }.sorted { ($0.closedWeek ?? 0) > ($1.closedWeek ?? 0) }
        let live: [JVMeetingSummary] = open.map { JVMeetingSummary.make(e, company: co, meeting: $0, names: names) }
        let history: [JVMeetingSummary] = shut.map { JVMeetingSummary.make(e, company: co, meeting: $0, names: names) }
        return JVBoardSummary(exists: true, companyName: co.name, live: live, history: history, canCall: st.members.count > 1, next: e.jvNextMeeting(),
                              waitingUpcoming: live.filter { !$0.urgent && $0.pending }.count, waitingUrgent: live.filter { $0.urgent && $0.pending }.count)
    }
}

struct JointVentureMeetingsView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    var companyID: Int

    enum Part: String, CaseIterable, Hashable { case upcoming = "Upcoming", urgent = "Urgent", history = "History" }

    @State private var part: Part = .upcoming
    @State private var voteFlow: JVVoteFlow?
    @State private var callFlow: JVCallFlow?
    @State private var syncedRevision = -1

    var body: some View {
        let summary: JVBoardSummary? = store.summary("jv.board.\(companyID)") { (e: GameEngine) -> JVBoardSummary in JVBoardSummary.make(e, companyID: companyID) }
        Group {
            if let s = summary, s.exists {
                VStack(spacing: 0) {
                    MBSegmented(selection: $part, items: Part.allCases, title: { $0.rawValue }, style: .tabs, label: "Meetings",
                                badges: [.upcoming: s.waitingUpcoming, .urgent: s.waitingUrgent])
                        .padding(.horizontal, MB.Space.page).padding(.bottom, MB.Space.s)
                    MBPager(items: Part.allCases, selection: $part) { (p: Part) in
                        MBScroll {
                            switch p {
                            case .upcoming: upcoming(s)
                            case .urgent: urgent(s)
                            case .history: history(s)
                            }
                            if p != .history && s.canCall {
                                Button { MBHaptics.play(.tick); call() } label: { Text("Put something to the board").frame(maxWidth: .infinity) }
                                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                                    .accessibilityIdentifier("jv-call")
                            }
                        }
                    }
                }
                .mbScreen(title: "Board meetings", subtitle: s.companyName)
            } else {
                MBEmptyState.nothingYet(title: "No board yet. Invite a friend to this company first.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mbScreen(title: "Board meetings")
            }
        }
        .fullScreenCover(item: $voteFlow) { (f: JVVoteFlow) in JVMeetingTalkView(flow: f) }
        .fullScreenCover(item: $callFlow) { (f: JVCallFlow) in JVCallTalkView(flow: f) }
        .task(id: store.revision) {
            guard syncedRevision != store.revision else { return }
            syncedRevision = store.revision
            JointVentureCoordinator.shared.attach(online.service)
            await JointVentureCoordinator.shared.sync(store)
        }
    }

    private func call() {
        guard let e = store.engine else { return }
        callFlow = JVCallFlow(store: store, engine: e, companyID: companyID)
    }

    @ViewBuilder private func upcoming(_ s: JVBoardSummary) -> some View {
        let list: [JVMeetingSummary] = s.live.filter { !$0.urgent }
        if list.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Next board meeting").mbText(.overline, color: MB.inkSoft)
                RealTimeLabel(JVClock.text(s.next), role: .cardFigure, color: MB.ink)
                Text("The board meets every real Monday. Nothing is on the agenda yet; an item needs 24 hours of notice, so a late one waits for the meeting after.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
        }
        ForEach(list) { (m: JVMeetingSummary) in meetingCard(m) }
    }

    @ViewBuilder private func urgent(_ s: JVBoardSummary) -> some View {
        let list: [JVMeetingSummary] = s.live.filter { $0.urgent }
        if list.isEmpty {
            MBEmptyState.nothingYet(title: "No emergency meeting. Any owner can call one when something cannot wait.")
        }
        ForEach(list) { (m: JVMeetingSummary) in meetingCard(m) }
    }

    @ViewBuilder private func history(_ s: JVBoardSummary) -> some View {
        if s.history.isEmpty {
            MBEmptyState.nothingYet(title: "No meetings yet. What each meeting decided is kept here.")
        }
        ForEach(s.history) { (m: JVMeetingSummary) in meetingCard(m) }
    }

    private func meetingCard(_ m: JVMeetingSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(m.planned ? "Weekly board meeting" : "Emergency meeting").mbText(.overline, color: MB.brass)
            Text(m.heading).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
            if m.closesAt > 0 && !m.closed {
                RealTimeLabel(m.counted)
            } else {
                Text(m.counted).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if m.lines.isEmpty { Text("Nothing to decide this time.").mbText(.body, color: MB.inkSoft) }
            ForEach(m.lines) { (l: JVMeetingSummary.Line) in itemBlock(l) }
            if m.canVote {
                Button { MBHaptics.play(.tick); voteFlow = JVVoteFlow(summary: m, store: store) } label: { Text("Open the meeting").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("jv-vote")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    private func itemBlock(_ l: JVMeetingSummary.Line) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(l.title).mbText(.name)
            Text("If this passes: \(l.effect)").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if l.takesMoneyOut { Text("Money leaves the company for its owners, so it needs the vote.").mbText(.caption, color: MB.caution) }
            if let t = l.tally {
                MBBoardTallyBar(yesPercent: t.yesPercent, noPercent: t.noPercent)
                Text("Yes so far: \(Figures.percentPoints(t.yesPercent, decimals: 0)) of all shares. It needs more than 50%.").mbText(.caption, color: MB.inkSoft)
            }
            if let passes = l.passes {
                HStack(spacing: MB.Space.s) {
                    MBPill(text: passes ? "Passed" : "Failed", direction: passes ? .up : .down)
                    Text(l.outcomeText).mbText(.caption, color: passes ? MB.gain : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, MB.Space.xs)
    }
}

extension MBTalkRouter {
    static func jointVentureParty(_ company: String) -> MBTalkParty {
        MBTalkParty(name: company, role: "Board meeting", icon: .boardTable)
    }

    static func jointVentureItemMessages(_ m: JVMeetingSummary, index: Int) -> [MBChatMessage] {
        let l: JVMeetingSummary.Line = m.lines[index]
        let party: MBTalkParty = jointVentureParty(m.companyName)
        let id: String = "jv.meeting.\(m.id).\(l.id)"
        let yes: Double = (l.tally?.yesPercent ?? 0) / 100
        return [
            MBChatMessage(id: id + ".item", kind: .theirs, sender: party, text: "\(l.title). If this passes: \(l.effect)"),
            MBChatMessage(id: id + ".vote", kind: .vote, vote: MBChatVote(seats: l.seats, yesShare: yes, needed: 0.5, result: nil))
        ]
    }

    static func jointVentureItemOptions(_ m: JVMeetingSummary, index: Int) -> [MBChatOption] {
        guard m.lines.indices.contains(index) else {
            return [MBChatOption(id: "cast", title: "Cast my votes", consequence: "\(m.lines.count) \(m.lines.count == 1 ? "item" : "items")", role: .positive)]
        }
        return [
            MBChatOption(id: "yes", title: "Vote for", role: .positive),
            MBChatOption(id: "no", title: "Vote against", role: .refusal),
            MBChatOption(id: "abstain", title: "Abstain", role: .neutral)
        ]
    }

    static func jointVentureMeeting(_ m: JVMeetingSummary) -> MBTalk {
        let party: MBTalkParty = jointVentureParty(m.companyName)
        let id: String = "jv.meeting.\(m.id)"
        let intro = MBChatMessage(id: id + ".intro", kind: .theirs, sender: party, text: m.heading)
        let first: [MBChatMessage] = m.lines.isEmpty ? [] : jointVentureItemMessages(m, index: 0)
        return MBTalk(id: id, kind: .jointVenture, party: party, title: m.planned ? "Weekly board meeting" : "Emergency meeting", status: .needsAnswer,
                      messages: [intro] + first, options: jointVentureItemOptions(m, index: 0))
    }

    static func jointVentureStep(_ m: JVMeetingSummary, index: Int) -> MBTalkStep {
        let party: MBTalkParty = jointVentureParty(m.companyName)
        if m.lines.indices.contains(index) {
            return MBTalkStep(messages: jointVentureItemMessages(m, index: index), options: jointVentureItemOptions(m, index: index), status: .needsAnswer)
        }
        let done = MBChatMessage(id: "jv.meeting.\(m.id).end", kind: .theirs, sender: party, text: "That is everything on the agenda.")
        return MBTalkStep(messages: [done], options: jointVentureItemOptions(m, index: index), status: .needsAnswer)
    }
}

@MainActor @Observable
final class JVVoteFlow: Identifiable {
    let id = UUID()
    let talk: MBTalk
    var cast = false
    private let summary: JVMeetingSummary
    private let store: GameStore
    private var picks: [Int: JVRules.Choice] = [:]
    private var index = 0

    init(summary: JVMeetingSummary, store: GameStore) {
        self.summary = summary
        self.store = store
        self.talk = MBTalkRouter.jointVentureMeeting(summary)
    }

    func answer(_ option: MBChatOption) -> MBTalkStep? {
        if option.id == "cast" {
            commit()
            cast = true
            let done = MBChatMessage(id: "jv.meeting.\(summary.id).cast", kind: .system, text: "Votes recorded.")
            return MBTalkStep(messages: [done], options: [], status: .resolved)
        }
        guard summary.lines.indices.contains(index) else { return nil }
        let choice: JVRules.Choice = option.id == "yes" ? .yes : option.id == "no" ? .no : .abstain
        picks[summary.lines[index].id] = choice
        index += 1
        return MBTalkRouter.jointVentureStep(summary, index: index)
    }

    private func commit() {
        let id: Int = summary.companyID, mid: Int = summary.id
        for l in summary.lines {
            let c: JVRules.Choice = picks[l.id] ?? l.mine ?? .abstain
            store.act { (g: inout GameEngine) -> Bool in g.jvVote(companyID: id, meetingID: mid, itemID: l.id, choice: c) }
        }
        Task { @MainActor in await JointVentureCoordinator.shared.sync(store) }
    }
}

struct JVMeetingTalkView: View {
    var flow: JVVoteFlow
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbMotion) private var motion
    @State private var sealed = false

    var body: some View {
        ZStack {
            TalkScreen(talk: flow.talk, branch: TalkBranch(answer: { (o: MBChatOption) -> MBTalkStep? in flow.answer(o) }))
            if sealed {
                MBSeal(text: "Cast")
                    .transition(motion.reduceMotion ? .opacity : .scale(scale: 1.3).combined(with: .opacity))
            }
        }
        .onChange(of: flow.cast) { _, now in
            guard now else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(200))
                withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.reward) { sealed = true }
                try? await Task.sleep(for: .milliseconds(600))
                dismiss()
                store.show("Votes recorded.", tone: "good")
            }
        }
    }
}

enum JVClock {
    static func text(_ d: Date) -> String { RealTimeWords.when(d) }

    static func closes(_ m: JointVenture.Meeting) -> String {
        m.closesAt.map { (t: Double) -> String in text(Date(timeIntervalSince1970: t)) } ?? GameCalendar.dateString(week: m.deadline)
    }

    static func votingOpen(_ m: JointVenture.Meeting, week: Int, now: Date = Date()) -> Bool {
        if m.closed { return false }
        if let closes = m.closesAt { return now.timeIntervalSince1970 < closes }
        return m.opened <= week && week <= m.deadline
    }

    static func heading(_ m: JointVenture.Meeting, company: String) -> String {
        if m.planned { return "\(company) weekly board meeting, \(closes(m))" }
        return "\(m.calledByTitle) called an emergency meeting: \(m.reason)"
    }
}

struct BoardProposal: Identifiable {
    let id = UUID()
    var companyID: Int
    var boardName: String
    var change: JointVenture.Change
    var title: String
    var effect: String
}

@MainActor
final class JVCallFlow: Identifiable {
    let id = UUID()
    let talk: MBTalk
    private let store: GameStore
    private let companyID: Int
    private let proposal: BoardProposal?
    private let party: MBTalkParty
    private let currency: Currency
    private let offered: [JVRules.Kind]
    private let top: (JVRules.Kind) -> Double
    private let next: Date
    private var kind: JVRules.Kind = .price
    private var down = true
    private var amount: Double = 0
    private var reason = ""
    private var seq = 0

    private static let reasons: [String] = ["The market has changed.", "The company needs it.", "It cannot wait."]

    init(store: GameStore, engine e: GameEngine, companyID: Int) {
        let co: Company? = e.state.company(companyID)
        let cur: Currency = co.map { e.currency(for: $0) } ?? e.homeCurrency
        let kinds: [JVRules.Kind] = [.price, .dividend, .hire, .sell, .dissolve]
        let list: [JVRules.Kind] = e.jvIsRemote(companyID: companyID) ? kinds.filter { (k: JVRules.Kind) -> Bool in k != .sell } : kinds
        let ceiling: Double = e.maximumDividend(companyID: companyID)
        let step: Double = max(1, cur.scaledPrice(1_000))
        let cap: Double = cur.scaledPrice(500_000)
        let party = MBTalkParty(name: "Venture secretary", role: co?.name ?? "", icon: .boardTable)
        self.store = store
        self.companyID = companyID
        self.proposal = nil
        self.party = party
        self.currency = cur
        self.offered = list
        self.next = e.jvNextMeeting()
        self.top = { (k: JVRules.Kind) -> Double in k == .dividend ? (ceiling / step).rounded(.down) * step : cap }
        let ask = MBChatMessage(id: "jv.call.0", kind: .theirs, sender: party, text: "What should the partners decide?")
        self.talk = MBTalk(id: "jv.call.\(companyID)", kind: .jointVenture, party: party, title: "Put to the board", status: .needsAnswer, messages: [ask],
                           options: Self.kindOptions(list, cur))
    }

    init?(store: GameStore, proposal p: BoardProposal) {
        guard let e = store.engine else { return nil }
        let party = MBTalkParty(name: "Venture secretary", role: p.boardName, icon: .boardTable)
        let when: Date = e.jvNextMeeting()
        self.store = store
        self.companyID = p.companyID
        self.proposal = p
        self.party = party
        self.currency = e.homeCurrency
        self.offered = []
        self.next = when
        self.top = { _ in 0 }
        let lines: [MBChatMessage] = [
            MBChatMessage(id: "jv.call.p.0", kind: .theirs, sender: party, text: p.effect.isEmpty ? p.title : "\(p.title). \(p.effect)"),
            MBChatMessage(id: "jv.call.p.1", kind: .theirs, sender: party,
                          text: "\(p.boardName) has co-owners, so this is a proposal. It passes only with yes votes from more than half of all shares. An owner who does not vote abstains.")
        ]
        self.talk = MBTalk(id: "jv.proposal.\(p.id.uuidString)", kind: .jointVenture, party: party, title: "Board decision", status: .needsAnswer, messages: lines,
                           options: Self.closingOptions(next: when))
    }

    private static func kindOptions(_ list: [JVRules.Kind], _ cur: Currency) -> [MBChatOption] {
        list.enumerated().map { (i: Int, k: JVRules.Kind) -> MBChatOption in
            MBChatOption(id: "kind.\(i)", title: k.title, consequence: JVRules.effect(k, amount: 0, steps: -1, money: { cur.amount($0) }), role: .neutral)
        }
    }

    private static func closingOptions(next: Date) -> [MBChatOption] {
        [
            MBChatOption(id: "add", title: "Add to next board meeting", consequence: "Next meeting \(JVClock.text(next))", role: .positive),
            MBChatOption(id: "now", title: "Decide now", consequence: "Every other owner has 24 hours to vote", role: .positive, holds: true)
        ]
    }

    private func line(_ text: String) -> MBChatMessage {
        seq += 1
        return MBChatMessage(id: "\(talk.id).s\(seq)", kind: .theirs, sender: party, text: text)
    }

    private func whyStep() -> MBTalkStep {
        let opts: [MBChatOption] = Self.reasons.enumerated().map { (i: Int, r: String) -> MBChatOption in MBChatOption(id: "why.\(i)", title: r, role: .neutral) }
        return MBTalkStep(messages: [line("Why now?")], options: opts, status: .needsAnswer)
    }

    func answer(_ o: MBChatOption) -> MBTalkStep? {
        if o.id.hasPrefix("kind."), let i = Int(o.id.dropFirst(5)), offered.indices.contains(i) {
            kind = offered[i]
            switch kind {
            case .price:
                return MBTalkStep(messages: [line("Which way should prices move?")],
                                  options: [MBChatOption(id: "dir.down", title: "Down", role: .neutral), MBChatOption(id: "dir.up", title: "Up", role: .neutral)], status: .needsAnswer)
            case .dividend:
                let cap: Double = top(.dividend)
                guard cap > 0 else {
                    return MBTalkStep(messages: [line("There is no profit to pay out. What else should the partners decide?")], options: Self.kindOptions(offered, currency), status: .needsAnswer)
                }
                let opts: [MBChatOption] = [0.25, 0.5, 0.75, 1].enumerated().map { (i: Int, f: Double) -> MBChatOption in
                    let a: Double = (cap * f).rounded()
                    return MBChatOption(id: "amt.\(i)", title: currency.amount(a),
                                        consequence: JVRules.effect(.dividend, amount: a, steps: 0, money: { currency.amount($0) }), role: .neutral)
                }
                return MBTalkStep(messages: [line("How much should be paid out?")], options: opts, status: .needsAnswer)
            default:
                amount = 0
                return whyStep()
            }
        }
        if o.id.hasPrefix("dir.") {
            down = o.id == "dir.down"
            return whyStep()
        }
        if o.id.hasPrefix("amt."), let i = Int(o.id.dropFirst(4)) {
            amount = (top(.dividend) * [0.25, 0.5, 0.75, 1][min(max(i, 0), 3)]).rounded()
            return whyStep()
        }
        if o.id.hasPrefix("why."), let i = Int(o.id.dropFirst(4)), Self.reasons.indices.contains(i) {
            reason = Self.reasons[i]
            return MBTalkStep(messages: [line("Add it to the next meeting, or decide now? Deciding now notifies every other owner.")], options: Self.closingOptions(next: next), status: .needsAnswer)
        }
        if o.id == "add" || o.id == "now" {
            return proposal == nil ? put(urgent: o.id == "now") : send(urgent: o.id == "now")
        }
        return nil
    }

    private func retry(_ text: String) -> MBTalkStep {
        MBTalkStep(messages: [line(text)], options: Self.closingOptions(next: next), status: .needsAnswer)
    }

    private func done(_ text: String) -> MBTalkStep {
        MBTalkStep(messages: [MBChatMessage(id: "\(talk.id).done", kind: .system, text: text)], options: [], status: .resolved)
    }

    private func put(urgent: Bool) -> MBTalkStep {
        let id: Int = companyID
        let k: JVRules.Kind = kind, a: Double = amount, d: Bool = down, r: String = reason
        guard let made = store.act({ (g: inout GameEngine) -> (item: JointVenture.Item?, problem: String?) in g.jvMakeItem(companyID: id, kind: k, amount: a, steps: d ? -1 : 1) }) else {
            return retry("That cannot be put to a vote now.")
        }
        guard let item = made.item else {
            MBHaptics.play(.refuse)
            store.show(made.problem ?? "That cannot be put to a vote now.", tone: "warn")
            return retry(made.problem ?? "That cannot be put to a vote now.")
        }
        if !urgent {
            let ok: Bool = store.act({ (g: inout GameEngine) -> Bool in g.jvQueue(companyID: id, item: item) }) ?? false
            guard ok else { MBHaptics.play(.refuse); store.show("There is no board to put it to.", tone: "warn"); return retry("There is no board to put it to.") }
            MBHaptics.play(.stamp)
            Task { @MainActor in await JointVentureCoordinator.shared.sync(store) }
            store.show("Added to the next board meeting.", tone: "good")
            return done("\"\(item.title)\" is on the agenda.")
        }
        let result = store.act { (g: inout GameEngine) -> JointVenture.CallResult in g.jvCallUrgent(companyID: id, reason: r, items: [item]) }
        switch result {
        case .called?:
            MBHaptics.play(.stamp)
            Task { @MainActor in await JointVentureCoordinator.shared.sync(store) }
            store.show("Emergency meeting called. The other owners have 24 hours to vote.", tone: "good")
            return done("Emergency meeting called.")
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
            return retry(why)
        case nil:
            return retry("That cannot be put to a vote now.")
        }
    }

    private func send(urgent: Bool) -> MBTalkStep {
        guard let p = proposal else { return retry("That cannot be put to a vote now.") }
        let result = store.act { (g: inout GameEngine) -> JointVenture.ProposeResult in g.jvPropose(companyID: p.companyID, change: p.change, urgent: urgent) }
        switch result {
        case .applied?:
            MBHaptics.play(.stamp)
            store.show(p.title + ".", tone: "good")
            return done(p.title + ".")
        case .added?:
            MBHaptics.play(.stamp)
            Task { @MainActor in await JointVentureCoordinator.shared.sync(store) }
            store.show("Added to the next board meeting.", tone: "good")
            return done("\"\(p.title)\" is on the agenda of \(p.boardName).")
        case .called?:
            MBHaptics.play(.stamp)
            Task { @MainActor in await JointVentureCoordinator.shared.sync(store) }
            store.show("Emergency meeting called. The other owners have 24 hours to vote.", tone: "good")
            return done("Emergency meeting called.")
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
            return retry(why)
        case nil:
            return retry("That cannot be put to a vote now.")
        }
    }
}

struct JVCallTalkView: View {
    var flow: JVCallFlow

    var body: some View {
        TalkScreen(talk: flow.talk, branch: TalkBranch(answer: { (o: MBChatOption) -> MBTalkStep? in flow.answer(o) }))
    }
}
