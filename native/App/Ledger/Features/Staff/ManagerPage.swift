import SwiftUI
import GameCore
import Countries
import Employees
import Finance
import Businesses
import Simulation

struct ManagerSheetSummary: ScreenSummary {
    var exists: Bool
    var companyName: String
    var managerID: Int?
    var managerName: String
    var firstName: String
    var face: String?
    var role: String
    var wage: Double
    var notice: Int?
    var desk: ManagerDesk?
    var wrongType: Bool
    var advisory: Bool
    var fee: Double
    var since: String = ""
}

struct ManagerPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var page: Page = .main

    @State private var talkRequest: HireRequest?
    @State private var payOpen = false
    @State private var payTopic: ContractTalk.Topic?
    @State private var findAnalyst = false
    @State private var explained: Int?
    @State private var shownCandidate = 0
    @State private var picked: String?
    @State private var assistantOpen = false
    @State private var assistantCandidates: [Int] = []

    enum Page: Equatable { case main, talk, direction, did, free, staffing, meeting, report, lead, dismissal, candidate(Int) }

    var body: some View {
        MBScroll(lazy: false) {
            scrolled.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, MB.Space.xl)
        }
        .mbScreen(title: title, subtitle: subtitle)
        .mbBack(page == .main ? nil : { stepBack() })
        .peopleRoom(companyID)
        .environment(\.openHire, { (r: HireRequest) -> Void in talkRequest = r })
        .mbSheet(isPresented: $assistantOpen, detent: .page) {
            AssistantSheet(companyID: companyID, candidates: $assistantCandidates)
                .environment(\.openHire, { (r: HireRequest) -> Void in
                    assistantOpen = false
                    store.push(.hireTalk(r))
                })
                .environment(store)
        }
        .animation(MBMotion.fade, value: page)
        .swipeBackEnabled(canStep: { page != .main }, step: { stepBack() })
        .navigationDestination(item: $talkRequest) { (r: HireRequest) in
            HireTalkHost(companyID: companyID, personID: r.personID, onHired: { (_: Int) -> Void in hired() }, request: r)
                .modifier(CompanyColours(companyID: companyID))
                .environment(store)
        }
        .navigationDestination(isPresented: $payOpen) {
            if let mid = summary?.managerID {
                ContractDiscussionHost(companyID: companyID, personID: mid, startTopic: payTopic)
                    .modifier(CompanyColours(companyID: companyID))
                    .environment(store)
            }
        }
        .navigationDestination(isPresented: $findAnalyst) {
            GroupDirectorHirePage(role: "ana").environment(store)
        }
    }

    private func stepBack() {
        picked = nil
        page = page == .lead ? .report : .main
    }

    private func openPay(_ topic: ContractTalk.Topic?) {
        payTopic = topic
        payOpen = true
    }

    private func hired() {
        talkRequest = nil
        page = .main
    }

    @ViewBuilder private var scrolled: some View {
        switch page {
        case .talk: deskPage { desk, co, cur in talk(desk, co, cur) }
        case .direction: deskPage { desk, co, _ in direction(desk, co.id) }
        case .did: deskPage { desk, co, cur in did(desk, co.id, cur) }
        case .free: deskPage { desk, co, cur in free(desk, co, cur) }
        case .staffing: StaffingPlanView(companyID: companyID)
        case .meeting: ManagerMeetingIdeas(companyID: companyID)
        case .report: reportPage
        case .lead: PersonLeadBody(companyID: companyID, personID: summary?.managerID ?? 0)
        case .dismissal: dismissalPage
        case .candidate(let id): candidatePage(id)
        case .main: mainPage
        }
    }

    private var title: String {
        let name: String = summary?.firstName ?? "Manager"
        switch page {
        case .talk, .direction: return "Talk to \(name)"
        case .did: return "What \(name) did"
        case .free: return "What \(name) may decide"
        case .staffing: return "Staffing plan"
        case .meeting: return "Meeting with \(name)"
        case .report: return "Report on \(name)"
        case .lead:
            let p: PeoplePronoun = PeoplePronoun.of(face: summary?.face, name: summary?.managerName ?? "")
            return "How well \(p.subject) leads"
        case .dismissal: return "Dismiss \(name)"
        case .candidate: return "Check \(candidateFirstName)"
        case .main:
            guard let s = summary else { return "Manager" }
            if s.managerID != nil { return s.managerName }
            return hasCandidates ? "Hire a manager" : "Manager"
        }
    }

    private var subtitle: String {
        guard let s = summary else { return "" }
        return page == .main && s.managerID != nil ? "\(s.role), \(s.companyName)" : s.companyName
    }

    private var hasCandidates: Bool {
        guard let e = store.engine else { return false }
        let cid: Int = companyID
        return !e.successorCandidates(companyID: cid).isEmpty
    }

    private var candidateFirstName: String {
        if case .candidate(let id) = page, let p = store.engine?.state.people[id] { return Self.firstName(p.name) }
        return "them"
    }

    private var summary: ManagerSheetSummary? {
        store.summary("manager.\(companyID)") { (e: GameEngine) -> ManagerSheetSummary in Self.build(e, companyID) }
    }

    private static func firstName(_ name: String) -> String { name.split(separator: " ").first.map(String.init) ?? "The manager" }

    private static func build(_ e: GameEngine, _ id: Int) -> ManagerSheetSummary {
        guard let co = e.state.company(id) else {
            return ManagerSheetSummary(exists: false, companyName: "", managerID: nil, managerName: "", firstName: "", face: nil, role: "", wage: 0, notice: nil,
                                       desk: nil, wrongType: false, advisory: false, fee: 0)
        }
        let cur: Currency = e.currency(for: co)
        let bd = e.tradeInfo(companyID: id)
        let role: String = bd.map { ManagerModel.title($0) } ?? "Manager"
        let m: Person? = co.managerID.flatMap { e.state.people[$0] }
        let notice: JSONValue = co.value("mgrNotice")
        return ManagerSheetSummary(exists: true, companyName: co.name, managerID: m?.id, managerName: m?.name ?? "", firstName: firstName(m?.name ?? ""),
                                   face: m?.faceKey, role: role, wage: e.state.managerWage(ofBusiness: co.id),
                                   notice: notice.isNull ? nil : notice["w"].int, desk: e.managerDesk(companyID: id),
                                   wrongType: m.map { (p: Person) -> Bool in bd.map { p.str("mtype") != $0.managerType } ?? false } ?? false,
                                   advisory: !(e.boardKey(companyID: id).map { (k: String) -> Bool in e.boardIsActive(key: k) } ?? false),
                                   fee: ManagerModel.searchFee(currency: cur),
                                   since: co.value(CompanyKey.managerStartWeek).isNull ? "" : GameCalendar.dateString(week: co.int(CompanyKey.managerStartWeek), dayOffset: 0))
    }

    @ViewBuilder private var mainPage: some View {
        if let s = summary, s.exists, let e = store.engine, let co = e.state.company(companyID) {
            let cur: Currency = e.currency(for: co)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if s.managerID != nil, let desk = s.desk { manage(s, desk, e, co, cur) } else { hire(s, e, co, cur) }
            }
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
        }
    }

    @ViewBuilder private func manage(_ s: ManagerSheetSummary, _ desk: ManagerDesk, _ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        PeopleCutout(face: s.face, name: s.managerName, height: 230, leaving: s.notice != nil)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("manager-header")
        headline(s, desk)
        if !desk.onTrack { helpBlock(s, desk) }
        figures(desk, cur)
        if s.wrongType { Text("Not the ideal type for this trade.").mbText(.caption, color: MB.caution) }
        if let w = s.notice {
            Text("Hire a successor before \(GameCalendar.dateString(week: w, dayOffset: 0)) and they will hand over.").mbText(.body, color: MB.caution)
                .fixedSize(horizontal: false, vertical: true)
            SuccessorSection(engine: e, company: co)
        }
        rows(s, desk, e, cur)
        alsoHere(e, co)
    }

    @ViewBuilder private func alsoHere(_ e: GameEngine, _ co: Company) -> some View {
        let cid: Int = co.id
        let sentence: String? = store.summary("groupMgmt") { (e: GameEngine) -> GroupDelegationSummary in GroupDelegationSummary.make(e) }?.sentences[cid]
        let assistant: Person? = e.state.people[co.value("asst")["npc"].int]
        let works: Bool = OwnerHours.works(co)
        MBRowStack(inset: 0) {
            PeopleLink(icon: nil, title: "Assistant manager", note: assistant?.name ?? "Optional: takes up to two jobs off your plate", id: "manager-assistant") {
                assistantOpen = true
            }
            if co.managerID == nil && !OwnerHours.crewRuns(co) {
                PeopleLink(icon: nil, title: "You work here", value: works ? "Yes" : "No", note: works ? "Tap to step out" : "Tap to step in", id: "manager-works-here") {
                    store.settle(store.act { $0.setWorksHere(companyID: cid, works: !works) }, works ? "You no longer work here." : "You work here again.")
                }
            }
        }
        if let sentence {
            Text(sentence).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("management-delegation")
        }
    }

    private func rows(_ s: ManagerSheetSummary, _ desk: ManagerDesk, _ e: GameEngine, _ cur: Currency) -> some View {
        let p: PeoplePronoun = PeoplePronoun.of(face: s.face, name: s.managerName)
        return MBRowStack(inset: 0) {
            if let ask = desk.asks.first {
                PeopleLink(icon: nil, title: "Answer \(p.object)", value: "\(desk.asks.count)", note: ask.title, id: "manager-answer") { page = .talk }
            }
            PeopleLink(icon: nil, title: "What \(p.subject) did", note: desk.actions.isEmpty ? "Nothing yet" : desk.actions.count.countText("thing"), id: "manager-did") { page = .did }
            PeopleLink(icon: nil, title: "How free \(p.subject) is", note: desk.authority.title, id: "manager-free") { page = .free }
            PeopleLink(icon: nil, title: "What \(p.subject) goes for", note: Self.aims.first { $0.direction == desk.direction }?.title ?? "", id: "manager-talk") { page = .direction }
            PeopleLink(icon: nil, title: "Pay and bonus", note: cur.amount(s.wage) + " a month", id: "manager-pay-talk") { openPay(nil) }
            PeopleLink(icon: nil, title: "Meet \(s.firstName)", note: ManagerMeeting.detail(e, companyID), id: "manager-meet") {
                if ManagerMeeting.hold(store, companyID, s.firstName) { page = .meeting }
            }
            PeopleLink(icon: nil, title: "Report on \(s.firstName)", note: "How \(p.subject) is doing", id: "manager-report") { page = .report }
            PeopleLink(icon: nil, title: s.advisory ? "Dismiss \(s.firstName)" : "Put it to the vote", note: s.advisory ? "Notice and severance" : "A vote by shares",
                       danger: true, id: "manager-dismiss") { page = .dismissal }
        }
    }

    @ViewBuilder private var reportPage: some View {
        if let s = summary, let id = s.managerID {
            PersonReportBody(companyID: companyID, personID: id, promote: { openPay(.promotion) }, talk: { openPay(nil) }, course: nil,
                             analyst: { findAnalyst = true }, lead: { page = .lead })
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { page = .main }
        }
    }

    @ViewBuilder private var dismissalPage: some View {
        if let s = summary, s.managerID != nil, let e = store.engine, let co = e.state.company(companyID) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                PeopleRoundFace(face: s.face, name: s.managerName)
                PeopleHeadline(title: s.advisory ? "Dismiss \(s.firstName)?" : "Put it to the vote?",
                               line: "You run \(s.companyName) yourself until you hire a new manager.")
                replaceControl(s, co, e.currency(for: co))
            }
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { page = .main }
        }
    }

    private func headline(_ s: ManagerSheetSummary, _ desk: ManagerDesk) -> some View {
        let title: String
        let line: String
        if let w = s.notice {
            title = "\(s.firstName) is leaving"
            line = "Leaves on \(GameCalendar.dateString(week: w, dayOffset: 0))."
        } else {
            title = Self.headline(desk, questions: desk.asks.count)
            line = "\(s.firstName) runs \(s.companyName)" + (s.since.isEmpty ? "." : " since \(s.since).")
        }
        return PeopleHeadline(title: title, line: line)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("manager-headline")
    }

    private func figures(_ desk: ManagerDesk, _ cur: Currency) -> some View {
        var list: [PeopleFigure] = []
        if let profit = desk.targets.first(where: { $0.id == "profit" }) {
            list.append(PeopleFigure(id: "manager-week", value: cur.amount(abs(profit.now)), caption: Self.resultWords(profit.now),
                                     tint: profit.now < 0 ? MB.loss : MB.ink))
        }
        let skill: String = Words.level(desk.skill, scale: .quality)
        list.append(PeopleFigure(id: "manager-skill", value: skill.prefix(1).uppercased() + skill.dropFirst(), caption: "skill"))
        list.append(PeopleFigure(id: "manager-mood", value: Self.moodWords(Words.level(desk.mood, scale: .mood)), caption: "likes the job"))
        return PeopleFigures(figures: list)
    }

    static func headline(_ desk: ManagerDesk, questions: Int) -> String {
        let losing: Bool = desk.targets.contains { (t: ManagerDesk.Target) -> Bool in t.id == "profit" && t.now < 0 }
        let week: String = !desk.onTrack ? missWords(desk) ?? "Behind target." : losing ? "On target, still losing money." : "Good week."
        let quiet: String = desk.onTrack ? "Nothing to ask you." : desk.timeUntilWeek != nil ? "You gave them more time." : "You can help."
        let ask: String = questions == 0 ? quiet : questions == 1 ? "One question for you." : "\(questions) questions for you."
        return week + " " + ask
    }

    static func resultWords(_ profit: Double) -> String { profit < 0 ? "lost this week" : "profit this week" }

    static func moodWords(_ word: String) -> String { word == "Content" ? "Fine" : word }

    static func missWords(_ desk: ManagerDesk) -> String? {
        guard let t = desk.targets.first(where: { (x: ManagerDesk.Target) -> Bool in !x.onTrack }) else {
            return desk.budgetOnTrack ? nil : "Over budget."
        }
        switch t.id {
        case "profit": return t.now < 0 ? "Losing money." : "Profit is low."
        case "team": return "Team is \(max(1, Int(saturating: (t.target - t.now).rounded()))) short."
        default: return "Rating is low."
        }
    }

    private func helpBlock(_ s: ManagerSheetSummary, _ desk: ManagerDesk) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("What you can do").mbText(.overline, color: MB.inkFaint)
            if let until = desk.timeUntilWeek {
                Text("\(s.firstName) has until \(GameCalendar.dateString(week: until, dayOffset: 0)). That month end does not count against them.")
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("manager-time-given")
            }
            MBRowStack(inset: 0) {
                ForEach(desk.help) { (h: ManagerHelp) in
                    PeopleLink(icon: nil, title: h.title, note: h.detail, id: "manager-help-" + h.id) { give(h) }
                }
                PeopleLink(icon: nil, title: "Change the plan", id: "manager-change-plan") { page = .free }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func give(_ h: ManagerHelp) {
        let id: Int = companyID
        MBHaptics.play(.tick)
        withAnimation(MBMotion.enter) {
            if store.act({ (e: inout GameEngine) -> Bool in e.giveManagerHelp(companyID: id, kind: h.kind) }) == true {
                store.show(h.done, tone: "good")
            }
        }
    }

    @ViewBuilder private func deskPage<Content: View>(@ViewBuilder _ content: @escaping (ManagerDesk, Company, Currency) -> Content) -> some View {
        if let s = summary, let desk = s.desk, let e = store.engine, let co = e.state.company(companyID) {
            VStack(alignment: .leading, spacing: MB.Space.l) { content(desk, co, e.currency(for: co)) }
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { page = .main }
        }
    }

    @ViewBuilder private func talk(_ desk: ManagerDesk, _ co: Company, _ cur: Currency) -> some View {
        if let a = desk.asks.first {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                HStack(alignment: .center, spacing: MB.Space.m) {
                    PeopleRoundFace(face: summary?.face, name: summary?.managerName ?? "")
                    PeopleSays(text: a.title, name: summary?.firstName ?? "")
                }
                if explained == a.id { PeopleSays(text: a.reason, name: summary?.firstName ?? "") }
                PeopleWideButton(title: "Approve", id: "manager-ask-approve-\(a.id)") { answer(a.id, 0) }
                if let weekly = store.engine?.managerWeeklyLimit(toAllow: a.id, companyID: co.id) {
                    PeopleWideButton(title: "Yes, and decide up to \(cur.amount(weekly)) a week yourself", primary: false, id: "manager-ask-allow-\(a.id)") {
                        allow(a.id, co.id, weekly, cur)
                    }
                }
                if explained != a.id && !a.reason.isEmpty {
                    PeopleWideButton(title: "Why now?", primary: false, id: "manager-ask-why-\(a.id)") {
                        withAnimation(MBMotion.enter) { explained = a.id }
                    }
                }
                Button("Not now") { answer(a.id, 1) }
                    .buttonStyle(MBQuietButtonStyle())
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("manager-ask-decline-\(a.id)")
                if desk.asks.count > 1 { Text("\(desk.asks.count - 1) more after this").mbText(.caption, color: MB.inkSoft) }
            }
            .id(a.id)
            .transition(.move(edge: .trailing).combined(with: .opacity))
        } else {
            Text("That is all for now.").mbText(.body, color: MB.inkSoft)
        }
    }

    private func answer(_ messageID: Int, _ option: Int) {
        withAnimation(MBMotion.enter) { _ = store.answer(messageID: messageID, option: option) }
    }

    private func allow(_ messageID: Int, _ cid: Int, _ weekly: Double, _ cur: Currency) {
        withAnimation(MBMotion.enter) {
            if store.act({ $0.letManagerDecide(companyID: cid, messageID: messageID) }) == true {
                store.show("Up to \(cur.compact(weekly)) a week is decided without asking you.", tone: "good")
            }
        }
    }

    @ViewBuilder private func did(_ desk: ManagerDesk, _ cid: Int, _ cur: Currency) -> some View {
        HStack(alignment: .center) {
            Text("Last 7 days vs your targets").mbText(.overline, color: MB.inkFaint)
            Spacer(minLength: MB.Space.s)
            MBStatusPill(text: desk.onTrack ? "On track" : "Off track", state: desk.onTrack ? .ok : .tight)
                .accessibilityIdentifier("manager-on-track")
        }
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ForEach(desk.targets) { (t: ManagerDesk.Target) in
                progressRow(title: t.title, value: figure(t, cur), goal: goalText(t, cur), fraction: fraction(t), good: t.onTrack)
            }
            progressRow(title: "Budget used", value: cur.amount(desk.spent), goal: "of " + cur.amount(desk.weeklyBudget), fraction: desk.weeklyBudget > 0 ? desk.spent / desk.weeklyBudget : (desk.spent > 0 ? 1 : 0), good: desk.budgetOnTrack)
        }
        section("What they did") { actions(desk, cid, cur) }
    }

    struct Aim: Identifiable {
        var id: String
        var direction: ManagerModel.Direction?
        var title: String
        var line: String
        var icon: MBIcon
    }

    static let aims: [Aim] = [
        Aim(id: "steady", direction: nil, title: "Keep it steady", line: "Prices like the others and some ads.", icon: .stats),
        Aim(id: "grow", direction: .grow, title: "More customers", line: "Lower prices and a lot of ads.", icon: .bell),
        Aim(id: "lean", direction: .lean, title: "Spend less", line: "Fewer ads and looking for ways to save.", icon: .minus),
        Aim(id: "quality", direction: .quality, title: "Better quality", line: "Higher prices and better equipment.", icon: .star),
        Aim(id: "cash", direction: .cash, title: "Save up cash", line: "Higher prices, few ads. Sales may slip.", icon: .bank),
    ]

    @ViewBuilder private func direction(_ desk: ManagerDesk, _ cid: Int) -> some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            PeopleRoundFace(face: summary?.face, name: summary?.managerName ?? "")
            PeopleSays(text: desk.managerLine.isEmpty ? "What should I go for?" : desk.managerLine + " What should I go for?", name: summary?.firstName ?? "")
                .accessibilityIdentifier("manager-line")
        }
        Text("You decide. You can change it any day.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        MBRowStack {
            ForEach(Self.aims) { (aim: Aim) in
                Button {
                    MBHaptics.play(.select)
                    picked = aim.id
                } label: {
                    MBRow(title: aim.title, subtitle: aim.line, leading: {
                        MBIconView(aim.icon, size: MB.Icon.m, color: MB.brass)
                    }, trailing: {
                        if aim.direction == desk.direction { MBIconView(.check, size: MB.Icon.m, color: MB.brass) }
                        else { MBIconView(.chevron, size: 14, color: MB.inkFaint) }
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityAddTraits(aim.direction == desk.direction ? .isSelected : [])
                .accessibilityIdentifier("manager-direction-" + aim.id)
            }
        }
        if let aim = Self.aims.first(where: { $0.id == picked }), aim.direction != desk.direction {
            Text(ManagerModel.directionLine(aim.direction)).mbText(.body).fixedSize(horizontal: false, vertical: true)
            PeopleWideButton(title: "Go for \(aim.title.lowercased())", id: "manager-direction-set") {
                _ = store.settle(store.act { $0.setDirection(companyID: cid, direction: aim.direction) }, "Direction: \(aim.title).", same: "That direction is set already.")
                picked = nil
            }
        } else {
            Text(desk.directionLine).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        PeopleLink(icon: .settings, title: "What \(summary?.firstName ?? "they") may decide", value: desk.authority.title, id: "manager-may-decide") { page = .free }
    }

    private func free(_ desk: ManagerDesk, _ co: Company, _ cur: Currency) -> some View {
        let cid: Int = co.id
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            section("Authority") {
                if store.ownerSetsAuthorityInGroup {
                    Text(desk.authority.title + ". You change this in Group.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("manager-authority-in-group")
                } else {
                    ManagerAuthorityBlock(companyID: cid)
                }
            }
            section("Weekly budget") { budgetBlock(desk, cid, cur) }
            section("Targets") { targetsBlock(desk, cid, cur) }
            section("Duties") { ManagerPremisesDuty(companyID: cid) }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.overline, color: MB.inkFaint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func shown(_ base: Double, rate: Double) -> Double { rate > 0 ? base / rate : base }

    private func budgetBlock(_ desk: ManagerDesk, _ cid: Int, _ cur: Currency) -> some View {
        let rate: Double = cur.rate > 0 ? cur.rate : 1
        let value = Binding<Double>(get: { Self.shown(desk.weeklyBudget, rate: rate) }, set: { (v: Double) in
            store.change { $0.setWeeklyBudget(companyID: cid, amount: v * rate) }
        })
        let top: Double = Self.shown(max(desk.weeklyBudget * 10, desk.budgetStep * 100), rate: rate)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("New hires and purchases").mbText(.name)
                    Text("per week").mbText(.caption)
                }
                Spacer(minLength: MB.Space.s)
                MBStepper(value: value, range: 0...top, step: Self.shown(desk.budgetStep, rate: rate), label: "Weekly budget", text: { (v: Double) -> String in cur.compact(v * rate) })
                    .accessibilityIdentifier("manager-budget-stepper")
            }
            MBProgressBar(fraction: desk.weeklyBudget > 0 ? desk.spent / desk.weeklyBudget : (desk.spent > 0 ? 1 : 0), tint: desk.budgetOnTrack ? MB.brass : MB.caution)
            Text("Used \(cur.amount(desk.spent)) this week \u{00B7} \(cur.amount(desk.left)) left").mbText(.caption)
                .accessibilityIdentifier("manager-budget-used")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ratingText(_ v: Double) -> String { v.oneDecimal }

    private func targetsBlock(_ desk: ManagerDesk, _ cid: Int, _ cur: Currency) -> some View {
        let rate: Double = cur.rate > 0 ? cur.rate : 1
        let profit: ManagerDesk.Target? = desk.targets.first { $0.id == "profit" }
        let team: ManagerDesk.Target? = desk.targets.first { $0.id == "team" }
        let rating: ManagerDesk.Target? = desk.targets.first { $0.id == "rating" }
        let step: Double = store.engine.flatMap { (e: GameEngine) -> Double? in
            e.state.company(cid).map { ManagerModel.profitStep($0, e.state, data: e.data) }
        } ?? desk.budgetStep
        return VStack(spacing: 0) {
            if let t = profit {
                let shown: Double = Self.shown(t.target, rate: rate)
                let unit: Double = Self.shown(step, rate: rate)
                MBRow(title: "Profit", subtitle: "a week") {
                    MBStepper(value: Binding<Double>(get: { shown }, set: { (v: Double) in store.change { $0.setProfitTarget(companyID: cid, amount: v * rate) } }),
                              range: min(0, shown * 2)...max(shown * 10, unit * 100), step: unit, label: "Profit target",
                              text: { (v: Double) -> String in cur.compact(v * rate) })
                }
                .accessibilityIdentifier("manager-target-profit")
            }
            if let t = team {
                Button { page = .staffing } label: {
                    MBRow(title: "Team size", subtitle: "Set role by role in the staffing plan", chevron: true) {
                        Text("\(Int(t.target))").mbText(.rowFigure)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("manager-headcount")
            }
            if let t = rating {
                MBRow(title: "Customer rating", subtitle: "out of 5") {
                    MBStepper(value: Binding<Double>(get: { t.target }, set: { (v: Double) in store.change { $0.setRatingTarget(companyID: cid, rating: v) } }),
                              range: 1...5, step: 0.1, decimals: 1, label: "Rating target")
                }
                .accessibilityIdentifier("manager-target-rating")
            }
        }
    }

    private func figure(_ t: ManagerDesk.Target, _ cur: Currency) -> String {
        switch t.id {
        case "profit": return cur.amount(t.now)
        case "rating": return t.known ? ratingText(t.now) : "No reviews yet"
        default: return "\(Int(t.now))"
        }
    }

    private func goalText(_ t: ManagerDesk.Target, _ cur: Currency) -> String {
        switch t.id {
        case "profit": return "target " + cur.amount(t.target)
        case "rating": return "target " + ratingText(t.target)
        default: return "target \(Int(t.target))"
        }
    }

    private func fraction(_ t: ManagerDesk.Target) -> Double {
        guard t.known else { return 1 }
        return t.target > 0 ? max(0, t.now) / t.target : t.onTrack ? 1 : 0
    }

    private func progressRow(title: String, value: String, goal: String, fraction: Double, good: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text(value).mbText(.rowFigure, color: good ? MB.gain : MB.caution)
                Text(goal).mbText(.caption)
            }
            MBProgressBar(fraction: fraction, tint: good ? MB.gain : MB.caution)
        }
        .accessibilityElement(children: .combine)
    }

    private func tone(_ kind: String) -> Color {
        switch kind {
        case "hire", "equipment", "service": return MB.gain
        case "letgo": return MB.loss
        default: return MB.brass
        }
    }

    private func verdicts(_ a: ManagerAction, _ cid: Int) -> some View {
        HStack(spacing: MB.Space.l) {
            verdictButton("Good call", .goodCall, a, cid)
            verdictButton("Ask me next time", .askNextTime, a, cid)
            Spacer(minLength: 0)
        }
    }

    private func verdictButton(_ title: String, _ verdict: ManagerVerdict, _ a: ManagerAction, _ cid: Int) -> some View {
        let chosen: Bool = a.verdict == verdict
        return Button {
            MBHaptics.play(.select)
            if store.act({ (e: inout GameEngine) -> Bool in e.judgeManagerAction(companyID: cid, actionID: a.id, verdict: verdict) }) == true {
                store.saved("manager told")
            }
        } label: {
            HStack(spacing: MB.Space.xs) {
                if chosen { MBIconView(.check, size: MB.Icon.s, color: MB.brass) }
                Text(title).mbText(.buttonS, color: chosen ? MB.brass : MB.inkSoft)
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("manager-action-\(a.id)-\(verdict == .goodCall ? "good" : "ask")")
    }

    @ViewBuilder private func actions(_ desk: ManagerDesk, _ cid: Int, _ cur: Currency) -> some View {
        if desk.actions.isEmpty {
            Text("Nothing yet. Everything they do on their own shows here with its reason.").mbText(.body, color: MB.inkSoft)
        } else {
            if let gain = ManagerGains.total(desk.actions.map { (a: ManagerAction) -> Double? in a.weeklyGain }) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(ManagerGains.text(gain, cur) + " a week").mbText(.cardFigure, color: gain < 0 ? MB.loss : MB.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Compared with doing nothing. An estimate.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("manager-gain")
            }
            VStack(spacing: 0) {
                ForEach(desk.actions) { (a: ManagerAction) in
                    HStack(alignment: .top, spacing: MB.Space.m) {
                        Circle().fill(tone(a.kind)).frame(width: MB.Space.s, height: MB.Space.s).padding(.top, MB.Space.snug)
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(a.title).mbText(.name).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: MB.Space.s)
                                if let gain = a.weeklyGain {
                                    Text(ManagerGains.text(gain, cur)).mbText(.rowFigure, color: gain < 0 ? MB.loss : MB.gain).accessibilityLabel("About \(ManagerGains.text(gain, cur)) a week")
                                } else if a.amount > 0 {
                                    Text("\u{2212}" + cur.amount(a.amount)).mbText(.rowFigure)
                                }
                            }
                            if a.weeklyGain != nil, a.amount > 0 { Text("Paid \(cur.amount(a.amount)) once").mbText(.caption, color: MB.inkSoft) }
                            if a.weekly != 0 {
                                Text(a.weekly > 0 ? "Saves \(cur.amount(a.weekly)) a week" : "Costs \(cur.amount(-a.weekly)) more a week")
                                    .mbText(.caption, color: a.weekly > 0 ? MB.gain : MB.inkSoft)
                            }
                            if !a.reason.isEmpty { Text(a.reason.prefix(1).uppercased() + a.reason.dropFirst()).mbText(.caption).fixedSize(horizontal: false, vertical: true) }
                        }
                    }
                    .padding(.vertical, MB.Space.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("manager-action-\(a.id)")
                    if a.teachable { verdicts(a, cid) }
                    MBHairline()
                }
            }
        }
    }

    @ViewBuilder private func replaceControl(_ s: ManagerSheetSummary, _ co: Company, _ cur: Currency) -> some View {
        let cid: Int = co.id
        let name: String = s.managerName
        let cname: String = s.companyName
        let refusal: String? = s.managerID.flatMap { id in store.engine?.teamPromiseRefusal(personID: id) }
        if let refusal {
            Text(refusal).mbText(.caption, color: MB.caution)
        } else if s.advisory {
            MBConfirmButton(title: "Dismiss \(s.firstName)", doneTitle: "Dismissed", tone: .danger, identifier: "manager-replace") {
                let sev: Double = store.act { $0.dismissManager(companyID: cid) } ?? 0
                if let gone = s.managerID { TeamWallMemory.shared.expectLeave(companyID: cid, ids: [gone]) }
                page = .main
                store.show("\(name) has gone. Paid \(cur.amount(sev)) in notice and severance. You run \(cname) yourself again.", tone: "n")
                MBHaptics.play(.refuse)
            }
        } else {
            Text("Somebody else owns part of \(cname), so replacing the manager is a vote by shares.").mbText(.caption).fixedSize(horizontal: false, vertical: true)
            MBConfirmButton(title: "Put it to the vote", doneTitle: "Put to the vote", tone: .gold, identifier: "manager-replace") {
                let r: ManagerModel.CEOChange? = store.act { $0.proposeCEOChange(companyID: cid) }
                switch r {
                case .dismissed?:
                    if let gone = s.managerID { TeamWallMemory.shared.expectLeave(companyID: cid, ids: [gone]) }
                    MBHaptics.play(.refuse)
                    store.show("\(name) has gone. You run \(cname) yourself again.", tone: "n")
                case .voteFailed(let p)?: store.show("The co-owners voted it down: \(Figures.percentPoints(Double(p), decimals: 0)) of the shares were for it.", tone: "warn")
                case .blocked(let w)?: store.show("You asked recently. Try again in \(w) \(w == 1 ? "week" : "weeks").", tone: "warn")
                case .refused(let why)?: store.show(why, tone: "warn")
                case nil: break
                }
            }
        }
    }

    @ViewBuilder private func hire(_ s: ManagerSheetSummary, _ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        let cid: Int = co.id
        let fee: String = cur.amount(s.fee)
        let people: [Person] = e.successorCandidates(companyID: cid)
        let listed: Bool = e.hasManagerShortlist(companyID: cid)
        if listed && !people.isEmpty {
            candidates(people, s, e, co, cur, fee)
        } else {
            Color.clear.frame(height: 200)
            PeopleHeadline(title: "You run it yourself today",
                           line: "A manager runs it day to day: hires, sets prices and orders goods. Goods are ordered by themselves only when you have a manager. You set the direction and the budget. Meet them every 2 months or they do worse.")
            if listed {
                Text("Everyone on the shortlist has taken another job. Search again.").mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let warning = e.managerWarning(companyID: cid) {
                Text(warning).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("manager-warning")
            }
            PeopleWideButton(title: "Search \u{00B7} \(fee)", id: "manager-search") { search(cid, fee) }
            Text("You pay this even if you hire nobody.").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity)
            hireFacts(e, co, cur, listed: listed)
            alsoHere(e, co)
        }
    }

    private func search(_ cid: Int, _ fee: String) {
        if let list = store.act({ $0.searchManagers(companyID: cid) }) ?? nil {
            shownCandidate = 0
            store.show("\(list.count.countText("person", plural: "people")) applied. Search paid: \(fee).", tone: "n")
        } else {
            MBHaptics.play(.refuse)
            store.show("Not enough cash for the search (\(fee)).", tone: "warn")
        }
    }

    private func hireFacts(_ e: GameEngine, _ co: Company, _ cur: Currency, listed: Bool) -> some View {
        let hours: Int = Int(saturating: co.ownerHours.rounded())
        let weekly: Double = e.managerWeekProfit(companyID: co.id)
        return VStack(spacing: 0) {
            MBRow(title: "Candidates", leading: { MBIconView(.team, size: MB.Icon.m, color: MB.brass) },
                  trailing: { Text(listed ? "None left" : "None until you search").mbText(.caption, color: MB.inkSoft) })
            MBRow(title: "Usual pay") { Text(cur.amount(e.goingRate(for: .manager, companyID: co.id)) + " a month").mbText(.caption, color: MB.inkSoft) }
            if hours > 0 {
                MBRow(title: "Your week here") { Text(hours.countText("hour")).mbText(.caption, color: MB.inkSoft) }
            }
            MBRow(title: weekly < 0 ? "Lost this week" : "Profit this week") { Text(cur.amount(abs(weekly))).mbText(.caption, color: weekly < 0 ? MB.loss : MB.inkSoft) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("manager-hire-facts")
    }

    static func strength(_ claimed: Double) -> String {
        claimed >= 80 ? "Very strong" : claimed >= 65 ? "Strong" : claimed >= 50 ? "Solid" : claimed >= 35 ? "Modest" : "Weak"
    }

    static func fit(type: String, wanted: String?) -> String {
        type == wanted ? "Good fit" : type == "gen" ? "Fair fit" : "Poor fit"
    }

    @ViewBuilder private func candidates(_ people: [Person], _ s: ManagerSheetSummary, _ e: GameEngine, _ co: Company, _ cur: Currency, _ fee: String) -> some View {
        let at: Int = min(max(shownCandidate, 0), people.count - 1)
        let p: Person = people[at]
        let facts = candidateFacts(e, p, s, co.id)
        let first: String = Self.firstName(p.name)
        PeopleCutout(face: p.faceKey, name: p.name, height: 250)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 30).onEnded { (g: DragGesture.Value) in
                guard abs(g.translation.width) > abs(g.translation.height) else { return }
                turn(g.translation.width < 0 ? 1 : -1, people.count)
            })
        if people.count > 1 {
            HStack(spacing: MB.Space.s) {
                ForEach(Array(people.enumerated()), id: \.element.id) { index, other in
                    Button {
                        MBHaptics.play(.select)
                        withAnimation(MBMotion.enter) { shownCandidate = index }
                    } label: {
                        MBPortrait(face: other.faceKey.map { MBArtKey.face($0) }, name: other.name, mood: nil, size: .m, label: other.name, ring: .none)
                            .padding(MB.Space.xxs)
                            .overlay(Circle().strokeBorder(index == at ? MB.brass : Color.clear, lineWidth: 2))
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityAddTraits(index == at ? .isSelected : [])
                    .accessibilityIdentifier("manager-candidate-face-\(index)")
                }
            }
        }
        Text(p.name).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("manager-candidate-\(p.id)")
        Text("Aged \(p.age). \(p.str("resume"))").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        PeopleFigures(figures: [
            PeopleFigure(id: "manager-candidate-ask", value: cur.amount(facts.ask), caption: "asks a month"),
            PeopleFigure(id: "manager-candidate-paper", value: Self.strength(p.claimedSkill), caption: p.flag("ref") ? "on paper, references checked" : "on paper, not checked"),
            PeopleFigure(id: "manager-candidate-fit", value: Self.fit(type: p.str("mtype"), wanted: e.tradeInfo(companyID: co.id)?.managerType),
                         caption: "for \(e.tradeName(co).lowercased())"),
        ])
        if let warning = e.managerWarning(companyID: co.id) {
            Text(warning).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("manager-warning")
        }
        PeopleWideButton(title: "Talk to \(first)", id: "hire-talk-terms") { talkRequest = facts.request }
        MBRowStack {
            PeopleLink(icon: .eye, title: "Check \(first)", value: "Questions, trial, references", id: "manager-candidate-check") { page = .candidate(p.id) }
            PeopleLink(icon: .magnifier, title: "Search again", value: fee, id: "manager-search") { search(co.id, fee) }
        }
    }

    private func turn(_ by: Int, _ count: Int) {
        guard count > 1 else { return }
        MBHaptics.play(.select)
        withAnimation(MBMotion.enter) { shownCandidate = (min(max(shownCandidate, 0), count - 1) + by + count) % count }
    }

    private struct CandidateFacts {
        var role: String
        var presents: String
        var ask: Double
        var request: HireRequest
    }

    private func candidateFacts(_ e: GameEngine, _ p: Person, _ s: ManagerSheetSummary, _ cid: Int) -> CandidateFacts {
        let market: Double = e.goingRate(for: .manager, companyID: cid)
        let impression: String = GameEngine.cvImpression(claimed: p.claimedSkill, experience: e.claimedExperienceYears(personID: p.id))
        let request = HireRequest(post: .manager, companyID: cid, personID: p.id, roleTitle: s.role, joinsInPlace: true, onHired: { hired() })
        return CandidateFacts(role: ManagerModel.typeTitles[p.str("mtype")] ?? s.role, presents: impression.prefix(1).uppercased() + String(impression.dropFirst()),
                              ask: p.value("ask").isNull ? market : p.num("ask"), request: request)
    }

    @ViewBuilder private func candidatePage(_ id: Int) -> some View {
        if let e = store.engine, let co = e.state.company(companyID), let p = e.state.people[id], let s = summary {
            let facts = candidateFacts(e, p, s, companyID)
            ManagerCandidateDetail(person: p, companyID: companyID, currency: e.currency(for: co), role: facts.role, presents: facts.presents, ask: facts.ask, request: facts.request)
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { page = .main }
        }
    }
}
