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
                    Text(s.coOwners == 0 ? "Nobody runs it but you. A board forms when you sell shares."
                                         : "Nobody runs it but you and your \(s.coOwners == 1 ? "co-owner" : "co-owners"). Hire a manager and they report here.")
                        .mbText(.body, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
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
    var table: MBBoardTableSummary
    private(set) var index = 0
    private(set) var ruling: ManagerModel.MeetingRuling?
    private(set) var skipped = false
    private(set) var carried = 0
    private(set) var voted = 0
    let points: [ManagerModel.BoardDecision]
    let guests: [ManagerModel.Attendee]
    private let vote: (String, String, Bool) -> ManagerModel.MeetingRuling?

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
                                    spoken: "Board meeting, \(seats.count) \(seats.count == 1 ? "seat" : "seats")",
                                    stake: max(0, 100 - others))
    }

    private static func seat(id: String, name: String, title: String, percent: Double, isYou: Bool) -> MBBoardSeat {
        MBBoardSeat(id: id, name: name, title: title, percent: percent, face: nil, isYou: isYou, isChair: false, isOpen: false, vote: .none, mood: nil)
    }

    var current: ManagerModel.BoardDecision? { index < points.count ? points[index] : nil }

    var isAnswered: Bool { ruling != nil || skipped }

    func answer(yes: Bool) {
        guard !isAnswered, let d = current else { return }
        guard let r = vote(d.key, d.id, yes) else {
            skipped = true
            return
        }
        ruling = r
        voted += 1
        if r.kind == .carried { carried += 1 }
        settle(r)
    }

    func advance() {
        guard isAnswered else { return }
        index += 1
        ruling = nil
        skipped = false
        var seats: [MBBoardSeat] = table.seats
        for n in seats.indices { seats[n].vote = .none }
        table = MBBoardTableSummary(seats: seats, yesPercent: 0, showsTally: false, seal: nil, dividend: nil, spoken: table.spoken,
                                    stake: seats.first { (x: MBBoardSeat) -> Bool in x.isYou }?.percent)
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
    @State private var failed = false
    @State private var started = false
    @Namespace private var ns

    var body: some View {
        Group {
            if let flow {
                LookPage(title: "Board meeting", detail: flow.current == nil ? "" : "\(flow.index + 1) of \(flow.points.count)") {
                    VStack(spacing: MB.Space.l) {
                        MBBoardTable(summary: flow.table, namespace: ns)
                        if let d = flow.current {
                            proposal(d, flow)
                        } else {
                            minutes(flow)
                        }
                    }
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

    private func proposal(_ d: ManagerModel.BoardDecision, _ flow: BoardMeetingFlow) -> some View {
        let company: Company? = store.engine?.state.company(d.companyID)
        let cost: String = d.cost > 0 ? (company.flatMap { (c: Company) -> String? in store.engine?.currency(for: c).amount(d.cost) } ?? "") : ""
        let asked: String = [company?.name ?? "", d.advisor.isEmpty ? "" : "asked by " + d.advisor].filter { !$0.isEmpty }.joined(separator: ", ")
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            if !asked.isEmpty { Text(asked).mbText(.caption, color: MB.inkSoft).lineLimit(2) }
            Text(d.title).mbText(.momentTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Text(d.effect).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if !d.reason.isEmpty {
                Text(d.advisor + ": " + d.reason).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if !cost.isEmpty {
                HStack {
                    Text("Cost now").mbText(.body, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Text(cost).mbText(.rowFigure, color: MB.ink)
                }
                .accessibilityElement(children: .combine)
            }
            if flow.isAnswered {
                Text(flow.ruling?.line ?? "This question is no longer on the table.")
                    .mbText(.bodyStrong, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Button(flow.index + 1 < flow.points.count ? "Next question" : "Finish") {
                    MBHaptics.play(.tick)
                    withAnimation(MBMotion.enter) { flow.advance() }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("board-next")
            } else {
                HStack(spacing: MB.Space.s) {
                    Button { cast(false, flow) } label: { Text("Vote no").frame(maxWidth: .infinity) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("board-vote-no")
                    Button { cast(true, flow) } label: { Text("Vote yes").frame(maxWidth: .infinity) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("board-vote-yes")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func minutes(_ flow: BoardMeetingFlow) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(flow.voted == 0 ? "Nothing was left on the table." : "\(flow.carried) of \(flow.voted) carried")
                .mbText(.pageTitle, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button("Close") { dismiss() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("board-close")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func cast(_ yes: Bool, _ flow: BoardMeetingFlow) {
        MBHaptics.play(.select)
        withAnimation(MBMotion.enter) { flow.answer(yes: yes) }
    }

    private func open() {
        guard !started else { return }
        started = true
        let k: [String] = keys
        let began: Bool? = store.act { (e: inout GameEngine) -> Bool in e.beginBoardMeeting(keys: k); return true }
        guard began != nil, let e = store.engine else { failed = true; return }
        let points: [ManagerModel.BoardDecision] = e.boardMeetingAgenda(keys: k)
        let guests: [ManagerModel.Attendee] = e.boardMeetingGuests(points)
        flow = BoardMeetingFlow(points: points, guests: guests, vote: { (key: String, id: String, yes: Bool) -> ManagerModel.MeetingRuling? in
            store.act { (e: inout GameEngine) -> ManagerModel.MeetingRuling? in e.voteOnBoardPoint(key: key, id: id, yes: yes) } ?? nil
        })
    }
}
