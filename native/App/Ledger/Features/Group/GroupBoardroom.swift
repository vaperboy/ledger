import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation
import Employees

struct GroupBoardroom: View {
    var engine: GameEngine
    var entity: GroupEntity

    private var companies: [Company] {
        entity.members.compactMap { (id: Int) -> Company? in engine.state.company(id) }.filter { (c: Company) -> Bool in c.status.isLive }
    }

    private var keys: [String] {
        var out: [String] = []
        for c in companies {
            if let k = engine.boardKey(companyID: c.id), !out.contains(k) { out.append(k) }
        }
        return out
    }

    var body: some View {
        BoardroomContent(engine: engine, key: engine.boardKey(companyID: entity.companyID) ?? "", keys: keys,
                         companies: companies)
    }
}

struct BoardroomContent: View {
    var engine: GameEngine
    var key: String
    var keys: [String]
    var companies: [Company]
    @Environment(GameStore.self) private var store
    @State private var meetingOpen = false

    private var soleOwned: Company? {
        guard companies.count == 1, let c = companies.first, !engine.hasBoard(companyID: c.id) else { return nil }
        return c
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            if let alone = soleOwned {
                if store.levelOpen(.jointVentures) { JointVenturePartnersCard(engine: engine, company: alone) } else { LevelLockCard(feature: .jointVentures) }
                BoardReviews(engine: engine, companies: companies, showsEmpty: false)
            } else {
                if !key.isEmpty { BoardTable(engine: engine, key: key) }
                BoardDecisions(engine: engine, keys: keys, meetingOpen: $meetingOpen)
                BoardReviews(engine: engine, companies: companies)
            }
        }
        .navigationDestination(isPresented: $meetingOpen) { BoardMeetingScreen(keys: keys) }
    }
}

struct BoardReviewSummary: ScreenSummary {
    struct ReviewRow: Equatable, Identifiable, Sendable {
        var companyID: Int
        var personID: Int
        var name: String
        var face: FaceKey?
        var subtitle: String
        var wait: Int
        var id: String { "\(companyID)-\(personID)" }
    }

    var rows: [ReviewRow]
    var coOwners: Int

    static func make(_ e: GameEngine, companyIDs: [Int]) -> BoardReviewSummary {
        var out: [ReviewRow] = []
        for id in companyIDs {
            guard let c = e.state.company(id) else { continue }
            for p in e.ownerCounterparts(companyID: id) where p.position == "manager" {
                var parts: [String] = []
                if companyIDs.count > 1 { parts.append(c.name) }
                parts.append(p.title)
                if let dir = e.companyDirective(companyID: id) { parts.append("Direction: " + OwnerMeetings.directiveLabel(dir).lowercased()) }
                out.append(ReviewRow(companyID: id, personID: p.id, name: p.name, face: FaceBook.key(of: p.id, in: e.state),
                                     subtitle: parts.joined(separator: " \u{00B7} "),
                                     wait: e.ownerTopics(companyID: id, personID: p.id).first?.waitWeeks ?? 0))
            }
        }
        let holders: [CoOwnership.Stake] = companyIDs.first.flatMap { (id: Int) -> Company? in e.state.company(id) }
            .map { (c: Company) -> [CoOwnership.Stake] in CoOwnership.stakes(c, youName: e.state.player.name) } ?? []
        return BoardReviewSummary(rows: out, coOwners: holders.filter { (x: CoOwnership.Stake) -> Bool in !x.isYou && x.shares > 0 }.count)
    }
}

struct BoardReviews: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var companies: [Company]
    var showsEmpty = true

    var body: some View {
        let ids: [Int] = companies.map { (c: Company) -> Int in c.id }
        if let s = store.summary("boardReviews." + ids.map { String($0) }.joined(separator: ","), { (e: GameEngine) -> BoardReviewSummary in BoardReviewSummary.make(e, companyIDs: ids) }) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if showsEmpty || !s.rows.isEmpty { Text("Quarterly review").mbText(.cardTitle, color: MB.ink) }
                if s.rows.isEmpty {
                    if showsEmpty {
                    MBEmptyState(drawing: .emptyBoardroom, title: s.coOwners == 0 ? "Nobody runs it but you. A board forms when you sell shares."
                                                                                                  : "Nobody runs it but you and your \(s.coOwners == 1 ? "co-owner" : "co-owners"). Hire a manager and they report here.")
                        .mbCard()
                        .accessibilityIdentifier("empty-boardroom")
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(s.rows) { (r: BoardReviewSummary.ReviewRow) in row(r) }
                    }
                    .mbCard()
                }
            }
        }
    }

    private func row(_ r: BoardReviewSummary.ReviewRow) -> some View {
        Button { MBHaptics.play(.tick); store.push(.reviewTalk(r.companyID, r.personID)) } label: {
            MBRow(title: r.name, subtitle: r.subtitle, leading: {
                MBPortrait(face: r.face.map { MBArtKey.face($0.string) }, name: r.name, mood: nil, size: .s, label: r.name, ring: .none)
            }, trailing: {
                if r.wait > 0 {
                    MBStatusPill(text: "Again in \(r.wait) \(r.wait == 1 ? "week" : "weeks")", state: .closed)
                } else {
                    MBChip(title: "Review", action: {})
                        .allowsHitTesting(false)
                }
            })
        }
        .buttonStyle(MBRowButtonStyle())
        .disabled(r.wait > 0)
        .accessibilityIdentifier("boardroom-review-\(r.personID)")
    }
}

struct OwnerReviewSummary: ScreenSummary {
    var scene: OwnerMeetings.Scene?
    var name: String
    var title: String
    var face: FaceKey?
    var hints: [String]

    static func make(_ e: GameEngine, companyID: Int, personID: Int) -> OwnerReviewSummary {
        let who: OwnerMeetings.Counterpart? = e.ownerCounterparts(companyID: companyID).first { (c: OwnerMeetings.Counterpart) -> Bool in c.id == personID }
        let topics: [OwnerMeetings.Topic] = e.ownerTopics(companyID: companyID, personID: personID)
        let scene: OwnerMeetings.Scene? = topics.first.flatMap { (t: OwnerMeetings.Topic) -> OwnerMeetings.Scene? in e.ownerScene(companyID: companyID, personID: personID, topic: t.id) }
        return OwnerReviewSummary(scene: scene, name: who?.name ?? "", title: who?.title ?? "", face: FaceBook.key(of: personID, in: e.state),
                                  hints: topics.prefix(2).map { (t: OwnerMeetings.Topic) -> String in t.label + ": " + t.hint })
    }
}

@MainActor
final class OwnerReviewFlow {
    private let talkID: String
    private let summary: OwnerReviewSummary
    private let groups: [String]
    private let party: MBTalkParty
    private let settle: ([OwnerMeetings.Choice]) -> (lines: [String], bad: Bool)
    private var picks: [String: String] = [:]
    private var stage = 0
    private var count = 0
    var result: (lines: [String], bad: Bool)?

    init(talkID: String, summary: OwnerReviewSummary, party: MBTalkParty, settle: @escaping ([OwnerMeetings.Choice]) -> (lines: [String], bad: Bool)) {
        self.talkID = talkID
        self.summary = summary
        self.party = party
        self.settle = settle
        let present: Set<String> = Set((summary.scene?.choices ?? []).map { (c: OwnerMeetings.Choice) -> String in c.group })
        groups = ["direction", "authority"].filter { present.contains($0) }
    }

    private func current(_ group: String) -> String? {
        summary.scene?.choices.first { (c: OwnerMeetings.Choice) -> Bool in c.group == group && c.preview.hasPrefix("Current.") }?.id
    }

    private var changes: [OwnerMeetings.Choice] {
        (summary.scene?.choices ?? []).filter { (c: OwnerMeetings.Choice) -> Bool in
            picks[c.group] == c.id && c.id != current(c.group)
        }
    }

    private func line(_ text: String) -> MBChatMessage {
        count += 1
        return MBChatMessage(id: "\(talkID).m\(count)", kind: .theirs, sender: party, text: text)
    }

    private func prompt(_ group: String) -> String { group == "direction" ? "Which way should the company go?" : "And how much may they decide alone?" }

    private func options(_ group: String) -> [MBChatOption] {
        let list: [OwnerMeetings.Choice] = (summary.scene?.choices ?? []).filter { (c: OwnerMeetings.Choice) -> Bool in c.group == group }
        return list.prefix(4).map { (c: OwnerMeetings.Choice) -> MBChatOption in
            MBChatOption(id: c.id, title: c.label, consequence: c.preview, role: .neutral, identifier: "boardroom-choice-\(c.id)")
        }
    }

    func opening() -> MBTalk {
        var messages: [MBChatMessage] = (summary.scene?.lines ?? []).map { (l: String) -> MBChatMessage in line(l) }
        messages += summary.hints.map { (h: String) -> MBChatMessage in line(h) }
        if let first = groups.first { messages.append(line(prompt(first))) }
        return MBTalk(id: talkID, kind: .review, party: party, title: "Quarterly review", status: .needsAnswer, messages: messages,
                      options: groups.first.map { (g: String) -> [MBChatOption] in options(g) } ?? [])
    }

    func answer(_ option: MBChatOption) -> MBTalkStep? {
        if option.id == "settle" {
            let r = settle(changes)
            result = r
            let text: String = r.lines.isEmpty ? "Nothing changed." : r.lines.joined(separator: " ")
            return MBTalkStep(messages: [line(text)], options: [], status: .resolved)
        }
        if option.id == "again" {
            picks = [:]
            stage = 0
            guard let first = groups.first else { return nil }
            return MBTalkStep(messages: [line(prompt(first))], options: options(first), status: .needsAnswer)
        }
        guard stage < groups.count else { return nil }
        picks[groups[stage]] = option.id
        stage += 1
        if stage < groups.count {
            return MBTalkStep(messages: [line(prompt(groups[stage]))], options: options(groups[stage]), status: .needsAnswer)
        }
        let blocked: String? = changes.isEmpty ? "Nothing differs from today." : nil
        return MBTalkStep(messages: [line("Shall we settle it?")], options: [
            MBChatOption(id: "settle", title: "Settle the review", role: .positive, blockedReason: blocked, identifier: "boardroom-review-settle"),
            MBChatOption(id: "again", title: "Choose again", role: .postpone)
        ], status: .needsAnswer)
    }
}

extension MBTalkRouter {
    @MainActor
    static func ownerReview(_ s: OwnerReviewSummary, companyID: Int, personID: Int,
                            settle: @escaping ([OwnerMeetings.Choice]) -> (lines: [String], bad: Bool)) -> (talk: MBTalk, flow: OwnerReviewFlow) {
        let party = MBTalkParty(name: s.name, role: s.title, face: s.face.map { MBArtKey.face($0.string) })
        let flow = OwnerReviewFlow(talkID: "review.\(companyID).\(personID)", summary: s, party: party, settle: settle)
        return (flow.opening(), flow)
    }
}

struct OwnerReviewHost: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var personID: Int
    @State private var built: (talk: MBTalk, flow: OwnerReviewFlow)?
    @State private var loaded = false

    var body: some View {
        Group {
            if let built {
                TalkScreen(talk: built.talk, branch: TalkBranch(answer: { (o: MBChatOption) -> MBTalkStep? in built.flow.answer(o) }))
            } else if loaded {
                MBEmptyState.nothingYet(title: "They are not here any more.", action: nil)
                    .mbScreen(title: "Review", showsBack: true)
            } else {
                MBGround().ignoresSafeArea()
            }
        }
        .onAppear { build() }
        .onDisappear {
            guard let r = built?.flow.result, !r.lines.isEmpty else { return }
            built?.flow.result = nil
            store.show(r.lines.joined(separator: " "), tone: r.bad ? "bad" : "good")
        }
    }

    private func build() {
        guard !loaded else { return }
        loaded = true
        let c: Int = companyID
        let p: Int = personID
        guard let e = store.engine else { return }
        let s: OwnerReviewSummary = OwnerReviewSummary.make(e, companyID: c, personID: p)
        guard let scene = s.scene else { return }
        let topic: String = scene.topic
        built = MBTalkRouter.ownerReview(s, companyID: c, personID: p, settle: { (picks: [OwnerMeetings.Choice]) -> (lines: [String], bad: Bool) in
            var lines: [String] = []
            var bad = false
            for pick in picks {
                let id: String = pick.id
                let r: OwnerMeetings.Outcome? = store.act { $0.ownerChoose(companyID: c, personID: p, topic: topic, choice: id) } ?? nil
                if let r { lines.append(r.text); if r.tone == "bad" { bad = true } }
            }
            return (lines, bad)
        })
    }
}

@MainActor @Observable
final class BoardMeetingFlow {
    private static let chair = MBTalkParty(name: "The board", role: "Board room", icon: .boardTable)

    var table: MBBoardTableSummary
    private let points: [ManagerModel.BoardDecision]
    private let guests: [ManagerModel.Attendee]
    private let vote: (String, String, Bool) -> ManagerModel.MeetingRuling?
    private var index = 0
    private var rulings: [ManagerModel.MeetingRuling] = []
    private var resolving = false
    private var count = 0

    init(points: [ManagerModel.BoardDecision], guests: [ManagerModel.Attendee], vote: @escaping (String, String, Bool) -> ManagerModel.MeetingRuling?) {
        self.points = points
        self.guests = guests
        self.vote = vote
        let others: Double = guests.reduce(0) { $0 + $1.percent }
        var seats: [MBBoardSeat] = [BoardMeetingFlow.seat(id: "you", name: "You", title: "You", percent: max(0, 100 - others), isYou: true)]
        seats += guests.filter { $0.present }.sorted { $0.percent > $1.percent }.map { (a: ManagerModel.Attendee) -> MBBoardSeat in
            BoardMeetingFlow.seat(id: a.id, name: a.name, title: "Co-owner", percent: a.percent, isYou: false)
        }
        table = MBBoardTableSummary(seats: seats, yesPercent: 0, showsTally: false, seal: nil, dividend: nil,
                                    spoken: "Board meeting, \(seats.count) \(seats.count == 1 ? "seat" : "seats")")
    }

    private static func seat(id: String, name: String, title: String, percent: Double, isYou: Bool) -> MBBoardSeat {
        MBBoardSeat(id: id, name: name, title: title, percent: percent, face: nil, isYou: isYou, isChair: false, isOpen: false, vote: .none, mood: nil)
    }

    private func message(_ kind: MBChatMessage.Kind, _ text: String = "") -> MBChatMessage {
        count += 1
        return MBChatMessage(id: "board.m\(count)", kind: kind, sender: kind == .theirs ? BoardMeetingFlow.chair : nil, text: text)
    }

    private func questionMessages() -> [MBChatMessage] {
        let d: ManagerModel.BoardDecision = points[index]
        var out: [MBChatMessage] = [message(.theirs, d.title + ": " + d.effect)]
        if !d.reason.isEmpty { out.append(message(.theirs, d.advisor + ": " + d.reason)) }
        return out
    }

    private func next(_ lead: [MBChatMessage]) -> MBTalkStep {
        if index < points.count {
            let options: [MBChatOption] = [
                MBChatOption(id: "yes", title: "Vote yes", role: .positive),
                MBChatOption(id: "no", title: "Vote no", role: .refusal)
            ]
            return MBTalkStep(messages: lead + questionMessages(), options: options, status: .needsAnswer)
        }
        var out: [MBChatMessage] = lead
        if rulings.isEmpty {
            out.append(message(.system, "Nothing was left on the table."))
        } else {
            let carried: Int = rulings.filter { $0.kind == .carried }.count
            var details: [MBChatOffer.Detail] = rulings.prefix(3).enumerated().map { (n: Int, r: ManagerModel.MeetingRuling) -> MBChatOffer.Detail in
                MBChatOffer.Detail(label: "Question \(n + 1)", value: r.kind == .carried ? "Carried" : "Not carried")
            }
            if rulings.count > 3 { details.append(MBChatOffer.Detail(label: "More", value: "and \(rulings.count - 3) more")) }
            var m = message(.offer)
            m.offer = MBChatOffer(kindLine: "The minutes", amount: Double(carried), unit: "carried", details: details)
            out.append(m)
        }
        return MBTalkStep(messages: out, options: [MBChatOption(id: "close", title: "Close", role: .neutral)], status: .needsAnswer)
    }

    func opening() -> MBTalk {
        var messages: [MBChatMessage] = [message(.system, "Board meeting, \(points.count) \(points.count == 1 ? "question" : "questions")")]
        let present: [ManagerModel.Attendee] = guests.filter { $0.present }.sorted { $0.arrives < $1.arrives }
        for a in present { messages.append(message(.system, "\(a.name) has joined")) }
        if present.isEmpty { messages.append(message(.system, "You hold every share. Your vote decides.")) }
        let step: MBTalkStep = next(messages)
        return MBTalk(id: "board.meeting", kind: .board, party: BoardMeetingFlow.chair, title: "Board meeting", status: step.status,
                      messages: step.messages, options: step.options)
    }

    func answer(_ option: MBChatOption) -> MBTalkStep? {
        guard !resolving, index < points.count else { return nil }
        resolving = true
        defer { resolving = false }
        let d: ManagerModel.BoardDecision = points[index]
        guard let r = vote(d.key, d.id, option.id == "yes") else {
            index += 1
            return next([message(.system, "This question is no longer on the table.")])
        }
        index += 1
        rulings.append(r)
        let present: [ManagerModel.Attendee] = r.attendees.filter { $0.present }
        let ordered: [ManagerModel.Attendee] = present.filter { $0.isYou } + present.filter { !$0.isYou }.sorted { $0.percent > $1.percent }
        let seats: [MBChatVote.Seat] = ordered.map { (a: ManagerModel.Attendee) -> MBChatVote.Seat in MBChatVote.Seat(face: nil, name: a.isYou ? "You" : a.name, yes: a.yes) }
        var ballot = message(.vote)
        ballot.vote = MBChatVote(seats: seats, yesShare: r.yesPercent / 100, needed: 0.5, result: r.kind == .carried ? .carried : .rejected)
        settle(r)
        return next([ballot, message(.system, r.line)])
    }

    private func settle(_ r: ManagerModel.MeetingRuling) {
        var seats: [MBBoardSeat] = table.seats
        for n in seats.indices {
            let mine: MBBoardSeat = seats[n]
            let a: ManagerModel.Attendee? = r.attendees.first { (x: ManagerModel.Attendee) -> Bool in mine.isYou ? x.isYou : x.id == mine.id }
            guard let a else { continue }
            seats[n].vote = a.present ? (a.yes ? .yes : .no) : .away
        }
        table = MBBoardTableSummary(seats: seats, yesPercent: r.yesPercent, showsTally: guests.contains { $0.present },
                                    seal: r.kind == .carried ? "Carried" : "Rejected", dividend: nil, spoken: table.spoken)
    }
}

struct BoardMeetingScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var keys: [String]
    @State private var flow: BoardMeetingFlow?
    @State private var talk: MBTalk?
    @State private var failed = false
    @State private var started = false
    @State private var tableOpen = false
    @Namespace private var ns

    var body: some View {
        Group {
            if let talk, let flow {
                TalkScreen(talk: talk, branch: TalkBranch(answer: { (o: MBChatOption) -> MBTalkStep? in
                    if o.id == "close" { dismiss(); return nil }
                    return flow.answer(o)
                }))
                .environment(\.mbShowTable, { tableOpen = true })
                .mbSheet(isPresented: $tableOpen, title: "The table", detent: .full) {
                    MBBoardTable(summary: flow.table, namespace: ns)
                }
            } else if failed {
                MBEmptyState.error(title: "The meeting could not start.", retry: { started = false; failed = false; open() })
                    .mbScreen(title: "Board meeting", showsBack: true)
            } else {
                MBGround().ignoresSafeArea()
            }
        }
        .task { open() }
    }

    private func open() {
        guard !started else { return }
        started = true
        let k: [String] = keys
        let began: Bool? = store.act { (e: inout GameEngine) -> Bool in e.beginBoardMeeting(keys: k); return true }
        guard began != nil, let e = store.engine else { failed = true; return }
        let points: [ManagerModel.BoardDecision] = e.boardMeetingAgenda(keys: k)
        let guests: [ManagerModel.Attendee] = e.boardMeetingGuests(points)
        let f = BoardMeetingFlow(points: points, guests: guests, vote: { (key: String, id: String, yes: Bool) -> ManagerModel.MeetingRuling? in
            store.act { (e: inout GameEngine) -> ManagerModel.MeetingRuling? in e.voteOnBoardPoint(key: key, id: id, yes: yes) } ?? nil
        })
        flow = f
        talk = f.opening()
    }
}
