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
                BoardSoleRoom(engine: engine, company: alone)
                BoardReviews(engine: engine, companies: companies, showsEmpty: false, heading: "Next review")
            } else if keys.allSatisfy({ (k: String) -> Bool in engine.boardOpenDecisions(key: k) == 0 && engine.boardDecisionList(key: k).isEmpty }) {
                BoardQuietRoom(engine: engine, key: key, keys: keys, companies: companies)
            } else {
                BoardDecisions(keys: keys, tableKey: key, meetingOpen: $meetingOpen) {
                    BoardReviews(engine: engine, companies: companies)
                }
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
        var date: String
        var id: String { "\(companyID)-\(personID)" }
    }

    var rows: [ReviewRow]
    var coOwners: Int

    var next: ReviewRow? { rows.min { (a: ReviewRow, b: ReviewRow) -> Bool in a.wait < b.wait } }

    static func when(_ weeks: Int, date: String) -> String { weeks <= 0 ? when(weeks) : when(weeks) + " \u{00B7} " + date }

    static func when(_ weeks: Int) -> String { weeks <= 0 ? "now" : "in \(weeks) \(weeks == 1 ? "week" : "weeks")" }

    static func make(_ e: GameEngine, companyIDs: [Int]) -> BoardReviewSummary {
        var out: [ReviewRow] = []
        for id in companyIDs {
            guard let c = e.state.company(id) else { continue }
            for p in e.ownerCounterparts(companyID: id) where p.position == "manager" {
                var parts: [String] = []
                if companyIDs.count > 1 { parts.append(c.name) }
                parts.append(p.title)
                if let dir = e.companyDirective(companyID: id) { parts.append("Direction: " + OwnerMeetings.directiveLabel(dir).lowercased()) }
                let wait: Int = e.ownerTopics(companyID: id, personID: p.id).first?.waitWeeks ?? 0
                out.append(ReviewRow(companyID: id, personID: p.id, name: p.name, face: FaceBook.key(of: p.id, in: e.state),
                                     subtitle: parts.joined(separator: " \u{00B7} "),
                                     wait: wait, date: GameCalendar.dateString(week: e.state.week + wait)))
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
    var heading = "Next meeting"

    var body: some View {
        let ids: [Int] = companies.map { (c: Company) -> Int in c.id }
        if let s = store.summary("boardReviews." + ids.map { String($0) }.joined(separator: ","), { (e: GameEngine) -> BoardReviewSummary in BoardReviewSummary.make(e, companyIDs: ids) }) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if showsEmpty || !s.rows.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        Text(heading).mbText(.cardTitle, color: MB.ink)
                        Spacer(minLength: MB.Space.s)
                        if let next = s.next { Text(BoardReviewSummary.when(next.wait, date: next.date)).mbText(.caption, color: MB.inkSoft) }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                }
                if s.rows.isEmpty {
                    if showsEmpty {
                        Text(s.coOwners == 0 ? "Nobody runs it but you. A board forms when you sell shares."
                                             : "Nobody runs it but you and your \(s.coOwners == 1 ? "co-owner" : "co-owners"). Hire a manager and they report here.")
                            .mbText(.body, color: MB.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("empty-boardroom")
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(s.rows) { (r: BoardReviewSummary.ReviewRow) in row(r) }
                    }
                }
            }
        }
    }

    private func row(_ r: BoardReviewSummary.ReviewRow) -> some View {
        Button { MBHaptics.play(.tick); store.push(.reviewTalk(r.companyID, r.personID)) } label: {
            MBRow(title: "Quarterly review", subtitle: r.name + " \u{00B7} " + r.subtitle, leading: {
                MBPortrait(face: r.face.map { MBArtKey.face($0.string) }, name: r.name, mood: nil, size: .s, label: r.name, ring: .none)
            }, trailing: {
                if r.wait > 0 {
                    MBStatusPill(text: BoardReviewSummary.when(r.wait), state: .closed)
                } else {
                    MBChip(title: "Open", action: {})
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
    var face: FaceKey?
    var company: String
    var headline: String
    var figures: [ReviewFigure]
    var views: [OwnerView]

    struct OwnerView: Equatable, Identifiable, Sendable {
        var id: String { name }
        var name: String
        var percent: Double
        var direction: String
        var line: String
        var face: FaceKey?
    }

    struct ReviewFigure: Equatable, Sendable {
        var value: String
        var label: String
        var change: Double
    }

    static func headline(_ q: QuarterReview) -> String {
        if q.months == 0 { return "A new quarter" }
        if q.profit < 0 { return "A losing quarter" }
        if let before = q.profitBefore, q.profit < before { return "A weaker quarter" }
        return q.profit > 0 ? "A strong quarter" : "A quiet quarter"
    }

    static func figures(_ q: QuarterReview, currency: Currency) -> [ReviewFigure] {
        var out: [ReviewFigure] = [ReviewFigure(value: currency.change(q.profit, compact: true), label: "profit", change: q.profit)]
        if let share = q.salesChange {
            out.append(ReviewFigure(value: Figures.percentChange(share, decimals: 0), label: "sales", change: share))
        } else {
            out.append(ReviewFigure(value: currency.compact(q.sales), label: "sales", change: 0))
        }
        if let rating = q.rating {
            out.append(ReviewFigure(value: rating.oneDecimal + " of 5", label: "from buyers", change: 0))
        }
        return out
    }

    static func make(_ e: GameEngine, companyID: Int, personID: Int) -> OwnerReviewSummary {
        let who: OwnerMeetings.Counterpart? = e.ownerCounterparts(companyID: companyID).first { (c: OwnerMeetings.Counterpart) -> Bool in c.id == personID }
        let topics: [OwnerMeetings.Topic] = e.ownerTopics(companyID: companyID, personID: personID)
        let scene: OwnerMeetings.Scene? = topics.first.flatMap { (t: OwnerMeetings.Topic) -> OwnerMeetings.Scene? in e.ownerScene(companyID: companyID, personID: personID, topic: t.id) }
        let company: Company? = e.state.company(companyID)
        let currency: Currency = company.map { (c: Company) -> Currency in e.currency(for: c) } ?? e.homeCurrency
        let quarter: QuarterReview? = e.quarterReview(companyID: companyID)
        var faces: [String: FaceKey] = [:]
        if let key = e.boardKey(companyID: companyID) {
            for m in CoOwnership.room(e.state, key: key).members {
                if let id = m.personID, let face = FaceBook.key(of: id, in: e.state) { faces[m.name] = face }
            }
        }
        let views: [OwnerView] = e.coOwnerViews(companyID: companyID).map { (v: CoOwnerView) -> OwnerView in
            OwnerView(name: v.name, percent: v.percent, direction: v.direction, line: v.line, face: faces[v.name])
        }
        return OwnerReviewSummary(scene: scene, name: who?.name ?? "", face: FaceBook.key(of: personID, in: e.state), company: company?.name ?? "",
                                  headline: quarter.map { (q: QuarterReview) -> String in headline(q) } ?? "",
                                  figures: quarter.map { (q: QuarterReview) -> [ReviewFigure] in figures(q, currency: currency) } ?? [],
                                  views: views)
    }
}

struct ReviewPicks: Equatable {
    static let order: [String] = ["direction", "authority"]
    static let currentMark = "Current. "

    var choices: [OwnerMeetings.Choice]
    private(set) var picks: [String: String] = [:]

    init(choices: [OwnerMeetings.Choice]) { self.choices = choices }

    var groups: [String] {
        let present: Set<String> = Set(choices.map { (c: OwnerMeetings.Choice) -> String in c.group })
        return Self.order.filter { present.contains($0) }
    }

    var open: String? { groups.first { picks[$0] == nil } }

    var changes: [OwnerMeetings.Choice] {
        choices.filter { (c: OwnerMeetings.Choice) -> Bool in picks[c.group] == c.id && !Self.isCurrent(c) }
    }

    var canSettle: Bool { open == nil && !changes.isEmpty }

    static func isCurrent(_ c: OwnerMeetings.Choice) -> Bool { c.preview.hasPrefix(currentMark) }

    static func words(_ c: OwnerMeetings.Choice) -> String {
        isCurrent(c) ? "Today. " + String(c.preview.dropFirst(currentMark.count)) : c.preview
    }

    static func prompt(_ group: String) -> String { group == "direction" ? "What should the next three months be about?" : "And how much may they decide alone?" }

    func options(_ group: String) -> [OwnerMeetings.Choice] { Array(choices.filter { $0.group == group }.prefix(4)) }

    func picked(_ group: String) -> OwnerMeetings.Choice? { choices.first { (c: OwnerMeetings.Choice) -> Bool in c.group == group && picks[group] == c.id } }

    mutating func pick(_ c: OwnerMeetings.Choice) { picks[c.group] = c.id }

    mutating func reopen(_ group: String) { picks[group] = nil }

    mutating func reset() { picks = [:] }
}

struct OwnerReviewHost: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var personID: Int
    @State private var summary: OwnerReviewSummary?
    @State private var picks = ReviewPicks(choices: [])
    @State private var result: (lines: [String], bad: Bool)?
    @State private var showsNumbers = false
    @State private var loaded = false

    var body: some View {
        Group {
            if let summary, let scene = summary.scene {
                LookPage(title: "Review", detail: summary.company, sky: 180) { page(summary, scene) }
            } else if loaded {
                MBEmptyState.nothingYet(title: "They are not here any more.", action: nil)
                    .mbScreen(title: "Review", showsBack: true)
            } else {
                MBGround().ignoresSafeArea()
            }
        }
        .onAppear { build() }
        .onDisappear {
            guard let r = result, !r.lines.isEmpty else { return }
            result = nil
            store.show(r.lines.joined(separator: " "), tone: r.bad ? "bad" : "good")
        }
    }

    private func page(_ s: OwnerReviewSummary, _ scene: OwnerMeetings.Scene) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(s.headline).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            GroupFigureRow(figures: s.figures.map { (f: OwnerReviewSummary.ReviewFigure) -> GroupFigure in
                GroupFigure(value: f.value, label: f.label, tint: f.change == 0 ? MB.ink : MB.change(f.change))
            })
            if let result {
                Text(result.lines.isEmpty ? "Nothing changed." : result.lines.joined(separator: " "))
                    .mbText(.bodyStrong, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("boardroom-review-result")
            } else {
                choices
            }
            ForEach(s.views) { (v: OwnerReviewSummary.OwnerView) in ownerView(v) }
            managerView(s, scene)
            if result == nil { buttons }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ForEach(picks.groups.filter { picks.picked($0) != nil }, id: \.self) { (group: String) in
                if let c = picks.picked(group) {
                    choiceRow(c, chosen: true) { picks.reopen(group) }
                    MBHairline()
                }
            }
            if let group = picks.open {
                Text(ReviewPicks.prompt(group)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                MBHairline()
                ForEach(picks.options(group)) { (c: OwnerMeetings.Choice) in
                    choiceRow(c, chosen: false) { picks.pick(c) }
                    MBHairline()
                }
            }
        }
    }

    private static func icon(_ id: String) -> MBIcon {
        switch id {
        case "dir:growth": return .chartUp
        case "dir:lean": return .coin
        case "dir:quality": return .star
        case "dir:cash": return .lock
        default: return .person
        }
    }

    private func choiceRow(_ c: OwnerMeetings.Choice, chosen: Bool, act: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.select)
            withAnimation(MBMotion.enter) { act() }
        } label: {
            MBRow(title: c.label, subtitle: ReviewPicks.words(c), chevron: !chosen,
                  leading: { MBIconView(Self.icon(c.id), size: MB.Icon.m, color: MB.brass) },
                  trailing: { if chosen { MBIconView(.check, size: MB.Icon.m, color: MB.brass) } })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("boardroom-choice-\(c.id)")
    }

    private func ownerView(_ v: OwnerReviewSummary.OwnerView) -> some View {
        let wants: String = OwnerMeetings.directiveLabel(v.direction)
        return HStack(alignment: .top, spacing: MB.Space.m) {
            MBPortrait(face: v.face.map { MBArtKey.face($0.string) }, name: v.name, mood: nil, size: .m, label: v.name, ring: .none)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(v.line).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text("\(v.name), \(Figures.percentPoints(v.percent, decimals: 0)) \u{00B7} \(wants)").mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .mbCard(lift: .flat)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("boardroom-review-view")
    }

    private func managerView(_ s: OwnerReviewSummary, _ scene: OwnerMeetings.Scene) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                MBPortrait(face: s.face.map { MBArtKey.face($0.string) }, name: s.name, mood: nil, size: .m, label: s.name, ring: .none)
                Text(scene.lines.last ?? "").mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Button(showsNumbers ? "Hide the numbers" : "See the numbers") {
                MBHaptics.play(.select)
                withAnimation(MBMotion.enter) { showsNumbers.toggle() }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .accessibilityIdentifier("boardroom-review-numbers")
            if showsNumbers {
                ForEach(Array(scene.lines.dropLast().enumerated()), id: \.offset) { (p: (offset: Int, element: String)) in
                    Text(p.element).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    private var buttons: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if picks.open == nil && picks.changes.isEmpty {
                Text("Nothing differs from today.").mbText(.caption, color: MB.inkSoft)
            }
            HStack(spacing: MB.Space.s) {
                Button { MBHaptics.play(.tick); withAnimation(MBMotion.enter) { picks.reset() } } label: { Text("Choose again").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .disabled(picks.picks.isEmpty)
                    .accessibilityIdentifier("boardroom-review-again")
                Button { settle() } label: { Text("Settle it").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(!picks.canSettle)
                    .accessibilityIdentifier("boardroom-review-settle")
            }
        }
    }

    private func settle() {
        guard let scene = summary?.scene, picks.canSettle, result == nil else { return }
        let c: Int = companyID
        let p: Int = personID
        let topic: String = scene.topic
        var lines: [String] = []
        var bad = false
        for pick in picks.changes {
            let id: String = pick.id
            let r: OwnerMeetings.Outcome? = store.act { $0.ownerChoose(companyID: c, personID: p, topic: topic, choice: id) } ?? nil
            if let r { lines.append(r.text); if r.tone == "bad" { bad = true } }
        }
        withAnimation(MBMotion.enter) { result = (lines, bad) }
    }

    private func build() {
        guard !loaded else { return }
        loaded = true
        guard let e = store.engine else { return }
        let s: OwnerReviewSummary = OwnerReviewSummary.make(e, companyID: companyID, personID: personID)
        summary = s
        picks = ReviewPicks(choices: s.scene?.choices ?? [])
    }
}

@MainActor @Observable
final class BoardMeetingFlow {
    struct Outcome: Identifiable, Equatable {
        var id: String
        var title: String
        var carried: Bool
        var yesShare: Double
        var cost: Double
    }

    private(set) var results: [Outcome] = []
    var table: MBBoardTableSummary
    private(set) var index = 0
    private(set) var ruling: ManagerModel.MeetingRuling?
    private(set) var skipped = false
    private(set) var carried = 0
    private(set) var voted = 0
    let points: [ManagerModel.BoardDecision]
    let guests: [ManagerModel.Attendee]
    let raised: Set<String>
    private let vote: (String, String, Bool) -> ManagerModel.MeetingRuling?

    init(points: [ManagerModel.BoardDecision], guests: [ManagerModel.Attendee], raised: Set<String> = [], faces: [String: FaceKey] = [:], chair: String = "",
         vote: @escaping (String, String, Bool) -> ManagerModel.MeetingRuling?) {
        self.raised = raised
        self.points = points
        self.guests = guests
        self.vote = vote
        let others: Double = guests.reduce(0) { $0 + $1.percent }
        var seats: [MBBoardSeat] = [BoardMeetingFlow.seat(id: "you", name: "You", title: "You", percent: max(0, 100 - others), isYou: true)]
        seats += guests.filter { $0.present }.sorted { $0.percent > $1.percent }.map { (a: ManagerModel.Attendee) -> MBBoardSeat in
            BoardMeetingFlow.seat(id: a.id, name: a.name, title: "Co-owner", percent: a.percent, face: faces[a.name], isYou: false)
        }
        for n in seats.indices { seats[n].isChair = seats[n].isYou ? chair == "you" : seats[n].name == chair }
        table = MBBoardTableSummary(seats: seats, yesPercent: 0, showsTally: false, seal: nil, dividend: nil,
                                    spoken: "Board meeting, \(seats.count) \(seats.count == 1 ? "seat" : "seats")",
                                    stake: max(0, 100 - others))
    }

    var yesShare: Double { ruling?.yesPercent ?? 0 }

    var someoneAway: Bool { table.seats.contains { (x: MBBoardSeat) -> Bool in x.vote == .away } || guests.contains { !$0.present } }

    private static func seat(id: String, name: String, title: String, percent: Double, face: FaceKey? = nil, isYou: Bool) -> MBBoardSeat {
        MBBoardSeat(id: id, name: name, title: title, percent: percent, face: face, isYou: isYou, isChair: false, isOpen: false, vote: .none, mood: nil)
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
        results.append(Outcome(id: d.id, title: d.title, carried: r.kind == .carried, yesShare: r.yesPercent, cost: d.cost))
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

    var body: some View {
        Group {
            if let flow {
                LookPage(title: "Board meeting", detail: flow.current == nil ? "" : "\(flow.index + 1) of \(flow.points.count)") {
                    VStack(spacing: MB.Space.l) {
                        if let d = flow.current {
                            BoardRound(seats: flow.table.seats, spoken: flow.table.spoken, note: { (seat: MBBoardSeat) -> String in BoardRound.voteNote(seat) })
                            proposal(d, flow)
                        } else {
                            BoardResultPage(keys: keys, places: BoardRoomPlace.places(flow.table.seats), voted: flow.voted, carried: flow.carried,
                                            results: flow.results, close: { dismiss() })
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

    private func figures(_ d: ManagerModel.BoardDecision) -> [GroupFigure] {
        guard let e = store.engine else { return [] }
        let currency: Currency = e.state.company(d.companyID).map { (c: Company) -> Currency in e.currency(for: c) } ?? e.homeCurrency
        let more: ManagerModel.BoardOutlook = e.boardOutlook(d)
        var out: [GroupFigure] = [GroupFigure(value: currency.amount(d.cost), label: "cost now")]
        if let others = more.toOthers, d.kind == "dividend" { out.append(GroupFigure(value: currency.compact(others), label: "to the others a quarter, about")) }
        if let mine = more.yourShare { out.append(GroupFigure(value: currency.compact(mine), label: d.kind == "dividend" ? "your share a quarter, about" : "your share")) }
        if let monthly = more.monthlyGain {
            out.append(GroupFigure(value: currency.change(monthly, compact: true), label: "a month, about", tint: MB.change(monthly)))
        }
        if let months = more.monthsToEarnBack {
            out.append(GroupFigure(value: "\(months) \(months == 1 ? "month" : "months")", label: "to earn it back"))
        }
        return out
    }

    private func proposal(_ d: ManagerModel.BoardDecision, _ flow: BoardMeetingFlow) -> some View {
        let asked: String = flow.raised.contains(d.id) ? "Asked by " + d.advisor : "Put forward by you"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(d.title).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(asked).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            GroupFigureRow(figures: figures(d))
            Text(d.effect).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if !d.reason.isEmpty {
                Text(d.reason).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            tally(flow)
            if flow.isAnswered {
                Text(flow.ruling?.line ?? "This question is no longer on the table.")
                    .mbText(.bodyStrong, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Button { MBHaptics.play(.tick); withAnimation(MBMotion.enter) { flow.advance() } } label: {
                    Text(flow.index + 1 < flow.points.count ? "Next question" : "Finish").frame(maxWidth: .infinity)
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("board-next")
            } else {
                HStack(spacing: MB.Space.s) {
                    Button { cast(false, flow) } label: { Text("Vote no").frame(maxWidth: .infinity) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .accessibilityIdentifier("board-vote-no")
                    Button { cast(true, flow) } label: { Text("Vote yes").frame(maxWidth: .infinity) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("board-vote-yes")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tally(_ flow: BoardMeetingFlow) -> some View {
        let look: PlayerLook = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
        let share: Double = max(0, min(100, flow.yesShare))
        let label: String = flow.someoneAway ? "Votes for, more than against is needed" : "Votes for, half is needed"
        return VStack(spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(label).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text(Figures.percentPoints(share, decimals: 0)).mbText(.rowFigure, color: MB.ink)
            }
            GeometryReader { (g: GeometryProxy) in
                ZStack(alignment: .leading) {
                    Capsule().fill(look.tile)
                    Capsule().fill(look.button).frame(width: g.size.width * share / 100)
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Figures.percentPoints(share, decimals: 0))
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
        let raised: Set<String> = Set(k.flatMap { (key: String) -> [String] in e.boardDecisionList(key: key).map { (d: ManagerModel.BoardDecision) -> String in d.id } })
        var faces: [String: FaceKey] = [:]
        for key in k {
            for m in CoOwnership.room(e.state, key: key).members {
                if let id = m.personID, let face = FaceBook.key(of: id, in: e.state) { faces[m.name] = face }
            }
        }
        let leader: CoOwnership.Member? = k.first.flatMap { (key: String) -> CoOwnership.Member? in CoOwnership.room(e.state, key: key).members.first { (m: CoOwnership.Member) -> Bool in m.isChair } }
        let chair: String = leader.map { (m: CoOwnership.Member) -> String in m.isYou ? "you" : m.name } ?? ""
        flow = BoardMeetingFlow(points: points, guests: guests, raised: raised, faces: faces, chair: chair, vote: { (key: String, id: String, yes: Bool) -> ManagerModel.MeetingRuling? in
            store.act { (e: inout GameEngine) -> ManagerModel.MeetingRuling? in e.voteOnBoardPoint(key: key, id: id, yes: yes) } ?? nil
        })
    }
}
