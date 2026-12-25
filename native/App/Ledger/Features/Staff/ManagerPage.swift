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
}

struct ManagerPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var page: Page = .main

    @State private var talkRequest: HireRequest?
    @State private var payOpen = false
    @State private var explained: Int?

    enum Page: Equatable { case main, talk, did, free, staffing, meeting, report, candidate(Int) }

    var body: some View {
        MBScroll(lazy: false) {
            scrolled.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, MB.Space.xl)
        }
        .mbScreen(title: title, subtitle: summary?.companyName ?? "", titleVisible: page != .main || summary?.managerID == nil)
        .mbBack(page == .main ? nil : { stepBack() })
        .modifier(CompanyColours(companyID: companyID))
        .environment(\.openHire, { (r: HireRequest) -> Void in talkRequest = r })
        .animation(MBMotion.fade, value: page)
        .swipeBackEnabled(canStep: { page != .main }, step: { stepBack() })
        .navigationDestination(item: $talkRequest) { (r: HireRequest) in
            HireTalkHost(companyID: companyID, personID: r.personID, onHired: { (_: Int) -> Void in hired() }, request: r)
                .modifier(CompanyColours(companyID: companyID))
                .environment(store)
        }
        .navigationDestination(isPresented: $payOpen) {
            if let mid = summary?.managerID {
                ContractDiscussionHost(companyID: companyID, personID: mid, startTopic: nil)
                    .modifier(CompanyColours(companyID: companyID))
                    .environment(store)
            }
        }
    }

    private func stepBack() { page = .main }

    private func hired() {
        talkRequest = nil
        page = .main
    }

    @ViewBuilder private var scrolled: some View {
        switch page {
        case .talk: deskPage { desk, co, cur in talk(desk, co, cur) }
        case .did: deskPage { desk, co, cur in did(desk, co.id, cur) }
        case .free: deskPage { desk, co, cur in free(desk, co, cur) }
        case .staffing: StaffingPlanView(companyID: companyID)
        case .meeting: ManagerMeetingIdeas(companyID: companyID)
        case .report: reportPage
        case .candidate(let id): candidatePage(id)
        default: mainPage
        }
    }

    private var title: String {
        switch page {
        case .talk: return summary?.firstName ?? "Manager"
        case .did: return "What \(summary?.firstName ?? "they") did"
        case .free: return "Targets and budget"
        case .staffing: return "Staffing plan"
        case .meeting: return "Meeting with \(summary?.firstName ?? "them")"
        case .report: return "Report on \(summary?.firstName ?? "them")"
        default: return "Manager"
        }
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
                                   fee: ManagerModel.searchFee(currency: cur))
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
        header(s, desk, cur)
        if let w = s.notice {
            let date: String = GameCalendar.dateString(week: w, dayOffset: 0)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MBStatusPill(text: "Leaving \(date)", state: .bad)
                Text("\(s.firstName) leaves on \(date). Hire a successor before then and they will hand over.").mbText(.body, color: MB.caution)
                SuccessorSection(engine: e, company: co)
            }
        }
        let missed: ManagerDesk.Target? = desk.targets.first { (x: ManagerDesk.Target) -> Bool in !x.onTrack }
        VStack(spacing: MB.Space.xs) {
            Text(Self.headline(desk, questions: desk.asks.count)).mbText(.pageTitle).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("manager-headline")
            if !desk.managerLine.isEmpty {
                Text("\u{201C}\(desk.managerLine)\u{201D}").mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("manager-line")
            }
        }
        .frame(maxWidth: .infinity)
        week(desk, cur)
        if let missed {
            progressRow(title: missed.title, value: figure(missed, cur), goal: goalText(missed, cur), fraction: fraction(missed), good: false)
                .accessibilityIdentifier("manager-missed-target")
        }
        if !desk.onTrack { helpBlock(s, desk) }
        MBRowStack(inset: 0) {
            if !desk.asks.isEmpty {
                row("Answer \(s.firstName)", desk.asks.count.countText("question"), id: "manager-answer") { page = .talk }
            }
            row("What \(s.firstName) did", desk.actions.isEmpty ? "Nothing yet" : desk.actions.count.countText("thing"), id: "manager-did") { page = .did }
            row("Targets and budget", desk.authority.title, id: "manager-free") { page = .free }
            row("Pay and bonus", cur.compact(s.wage) + " a month", id: "manager-pay-talk") { payOpen = true }
            row("Meet \(s.firstName)", ManagerMeeting.detail(e, companyID), id: "manager-meet") { if ManagerMeeting.hold(store, companyID, s.firstName) { page = .meeting } }
            row("Report on \(s.firstName)", "Results and how they are doing", id: "manager-report") { page = .report }
        }
    }

    @ViewBuilder private var reportPage: some View {
        if let s = summary, let id = s.managerID, let e = store.engine, let co = e.state.company(companyID) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                PersonReportBody(companyID: companyID, personID: id)
                replaceControl(s, co, e.currency(for: co))
            }
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { page = .main }
        }
    }

    private func week(_ desk: ManagerDesk, _ cur: Currency) -> some View {
        HStack(alignment: .top, spacing: MB.Space.xl) {
            if let profit = desk.targets.first(where: { $0.id == "profit" }) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(cur.amount(abs(profit.now))).mbText(.cardFigure, color: profit.now < 0 ? MB.loss : MB.ink).lineLimit(1).minimumScaleFactor(0.6)
                    Text(Self.resultWords(profit.now)).mbText(.caption, color: MB.inkSoft)
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(Self.moodWords(Words.level(desk.mood, scale: .mood))).mbText(.cardFigure).lineLimit(1).minimumScaleFactor(0.6)
                Text("likes the job").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    static func headline(_ desk: ManagerDesk, questions: Int) -> String {
        let losing: Bool = desk.targets.contains { (t: ManagerDesk.Target) -> Bool in t.id == "profit" && t.now < 0 }
        let week: String = !desk.onTrack ? missWords(desk) ?? "Behind target." : losing ? "On target, still losing money." : "Good week."
        let quiet: String = desk.onTrack ? "Nothing to ask you." : desk.timeUntilWeek != nil ? "You gave them more time." : "You can help."
        let ask: String = questions == 0 ? quiet : questions == 1 ? "One question for you." : "\(questions) questions for you."
        return week + " " + ask
    }

    static func resultWords(_ profit: Double) -> String { profit < 0 ? "lost a week" : "profit a week" }

    static func moodWords(_ word: String) -> String { word == "Content" ? "Fine" : word }

    static func skillLine(company: String, level: String) -> String {
        let word: String = level.lowercased()
        return "Runs \(company) \u{00B7} " + (word == "strong" ? "good at the job" : "\(word) at the job")
    }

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
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("What you can do").mbText(.overline, color: MB.inkFaint)
            if let until = desk.timeUntilWeek {
                Text("\(s.firstName) has until \(GameCalendar.dateString(week: until, dayOffset: 0)). That month end does not count against them.")
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("manager-time-given")
            }
            ForEach(desk.help) { (h: ManagerHelp) in
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    if h.id == desk.help.first?.id {
                        Button(h.title) { give(h) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("manager-help-" + h.id)
                    } else {
                        Button(h.title) { give(h) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("manager-help-" + h.id)
                    }
                    Text(h.detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            if desk.help.isEmpty {
                Button("Change the plan") { MBHaptics.play(.tick); page = .free }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("manager-change-plan")
            } else {
                Button("Change the plan") { MBHaptics.play(.tick); page = .free }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("manager-change-plan")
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

    private func row(_ title: String, _ detail: String, id: String, _ open: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            MBRow(title: title, chevron: true) { Text(detail).mbText(.caption, color: MB.inkSoft) }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(id)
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
                SeatPortrait(personID: summary?.managerID, face: summary?.face, mood: desk.mood, size: .l)
                    .frame(maxWidth: .infinity)
                bubble(a.title)
                if explained == a.id { bubble(a.reason) }
                VStack(spacing: MB.Space.s) {
                    Button("Approve") { answer(a.id, 0) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("manager-ask-approve-\(a.id)")
                    if let weekly = store.engine?.managerWeeklyLimit(toAllow: a.id, companyID: co.id) {
                        Button("Yes, and decide up to \(cur.compact(weekly)) a week yourself") { allow(a.id, co.id, weekly, cur) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("manager-ask-allow-\(a.id)")
                    }
                    if explained != a.id && !a.reason.isEmpty {
                        Button("Why now?") { withAnimation(MBMotion.enter) { explained = a.id } }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("manager-ask-why-\(a.id)")
                    }
                    Button("Not now") { answer(a.id, 1) }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("manager-ask-decline-\(a.id)")
                }
                .frame(maxWidth: .infinity)
                .padding(.top, MB.Space.l)
                if desk.asks.count > 1 { Text("\(desk.asks.count - 1) more after this").mbText(.caption, color: MB.inkSoft) }
            }
            .id(a.id)
            .transition(.move(edge: .trailing).combined(with: .opacity))
        } else {
            Text("That is all for now.").mbText(.body, color: MB.inkSoft)
        }
    }

    private func bubble(_ text: String) -> some View {
        Text(text).mbText(.body)
            .fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.l)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.well))
            .padding(.trailing, MB.Space.xl)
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

    private func free(_ desk: ManagerDesk, _ co: Company, _ cur: Currency) -> some View {
        let cid: Int = co.id
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            section("Authority") { authorityBlock(desk, cid) }
            section("Weekly budget") { budgetBlock(desk, cid, cur) }
            section("Direction") { directionBlock(desk, cid) }
            section("Targets") { targetsBlock(desk, cid, cur) }
            section("Duties") { ManagerPremisesDuty(companyID: cid) }
        }
    }

    private func header(_ s: ManagerSheetSummary, _ desk: ManagerDesk, _ cur: Currency) -> some View {
        VStack(spacing: MB.Space.xs) {
            MBPortrait(face: s.face.flatMap { (f: String) -> MBArtKey? in FaceKey(f) == nil ? nil : MBArtKey.face(f) }, name: s.managerName,
                       mood: desk.mood, size: .hero, label: s.managerName, state: s.notice != nil ? .leaving : .rest)
            Text(s.managerName).mbText(.screenTitle).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Text(Self.skillLine(company: s.companyName, level: Words.level(desk.skill, scale: .quality))).mbText(.caption, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if s.wrongType { Text("Not the ideal type for this trade.").mbText(.caption, color: MB.caution) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("manager-header")
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.overline, color: MB.inkFaint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func shortTitle(_ d: ManagerModel.Direction?) -> String {
        switch d {
        case nil: return "Steady"
        case .grow?: return "Grow"
        case .lean?: return "Lean"
        case .quality?: return "Quality"
        case .cash?: return "Cash"
        }
    }

    private func directionBlock(_ desk: ManagerDesk, _ cid: Int) -> some View {
        let current: ManagerModel.Direction? = desk.direction
        let items: [ManagerModel.Direction?] = [nil] + ManagerModel.Direction.allCases.map { (d: ManagerModel.Direction) -> ManagerModel.Direction? in d }
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBSegmented(selection: Binding<ManagerModel.Direction?>(get: { current }, set: { (d: ManagerModel.Direction?) in
                guard d != current else { return }
                let name: String = Self.shortTitle(d)
                _ = store.settle(store.act { $0.setDirection(companyID: cid, direction: d) }, "Direction: \(name).", same: "That direction is set already.")
            }), items: items, title: { Self.shortTitle($0) }, style: .tabs, label: "Direction", identifier: { "manager-direction-" + Self.shortTitle($0).lowercased() })
            Text(desk.directionLine).mbText(.caption).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func authorityBlock(_ desk: ManagerDesk, _ cid: Int) -> some View {
        let current: Authority = desk.authority
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBSegmented(selection: Binding<Authority>(get: { current }, set: { (a: Authority) in
                guard a != current else { return }
                _ = store.settle(store.act { $0.setManagerAuthority(companyID: cid, authority: a) }, "Authority: \(a.title).", same: "That authority is set already.")
            }), items: Authority.allCases, title: { $0.title }, style: .tabs, label: "Authority", identifier: { "manager-authority-\($0.rawValue)" })
            VStack(spacing: 0) {
                ForEach(desk.powers) { (p: ManagerDesk.Power) in
                    MBRow(title: p.title) {
                        Text(p.text).mbText(.buttonS, color: p.allowed ? MB.gain : MB.caution)
                    }
                    .accessibilityIdentifier("manager-power-" + p.id)
                }
            }
        }
    }

    private func budgetBlock(_ desk: ManagerDesk, _ cid: Int, _ cur: Currency) -> some View {
        let value = Binding<Double>(get: { desk.weeklyBudget }, set: { (v: Double) in
            store.change { $0.setWeeklyBudget(companyID: cid, amount: v) }
        })
        let top: Double = max(desk.weeklyBudget * 10, desk.budgetStep * 100)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("New hires and purchases").mbText(.name)
                    Text("per week").mbText(.caption)
                }
                Spacer(minLength: MB.Space.s)
                MBStepper(value: value, range: 0...top, step: desk.budgetStep, label: "Weekly budget", text: { (v: Double) -> String in cur.compact(v) })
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
        let profit: ManagerDesk.Target? = desk.targets.first { $0.id == "profit" }
        let team: ManagerDesk.Target? = desk.targets.first { $0.id == "team" }
        let rating: ManagerDesk.Target? = desk.targets.first { $0.id == "rating" }
        return VStack(spacing: 0) {
            if let t = profit {
                MBRow(title: "Profit", subtitle: "a week") {
                    MBStepper(value: Binding<Double>(get: { t.target }, set: { (v: Double) in store.change { $0.setProfitTarget(companyID: cid, amount: v) } }),
                              range: min(0, t.target * 2)...max(t.target * 10, desk.budgetStep * 100), step: desk.budgetStep, label: "Profit target",
                              text: { (v: Double) -> String in cur.compact(v) })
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
        VStack(spacing: MB.Space.xs) {
            SeatPortrait(personID: nil, face: nil, mood: nil, size: .l)
            Text("Hire a \(s.role.lowercased())").mbText(.screenTitle).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        hireFacts(e, co, cur)
        Text("They hire, set prices and buy what is needed. You say how much they may spend. Meet them every 2 months or they do worse.")
            .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        if let warning = e.managerWarning(companyID: cid) {
            Text(warning).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("manager-warning")
        }
        if listed {
            if people.isEmpty {
                Text("Everyone on the shortlist has taken another job. Search again.").mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                CandidateHireList(people: people, emptyText: "") { p in
                    let facts = candidateFacts(e, p, s, cid)
                    ManagerCandidateCard(person: p, currency: cur, role: facts.role, presents: facts.presents, ask: facts.ask, request: facts.request, onOpen: { page = .candidate(p.id) })
                }
            }
            Button("Search again \u{00B7} \(fee)") { search(cid, fee) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("manager-search")
        } else {
            Button("Find 4 people \u{00B7} \(fee)") { search(cid, fee) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("manager-search")
            Text("You pay this even if you hire nobody.").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity)
        }
    }

    private func search(_ cid: Int, _ fee: String) {
        if let list = store.act({ $0.searchManagers(companyID: cid) }) ?? nil {
            store.show("\(list.count.countText("candidate")) found. Search paid: \(fee).", tone: "n")
        } else {
            MBHaptics.play(.refuse)
            store.show("Not enough cash for the search (\(fee)).", tone: "warn")
        }
    }

    private func hireFacts(_ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        let hours: Int = Int(saturating: co.ownerHours.rounded())
        let weekly: Double = ManagerModel.weeklyProfit(co)
        return HStack(alignment: .top, spacing: MB.Space.l) {
            if hours > 0 { fact(hours.countText("hour"), "of your week here") }
            fact(cur.compact(e.goingRate(for: .manager, companyID: co.id)), "usual pay a month")
            fact(cur.compact(abs(weekly)), weekly < 0 ? "lost a week" : "profit a week")
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("manager-hire-facts")
    }

    private func fact(_ value: String, _ caption: String) -> some View {
        VStack(spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure).lineLimit(1).minimumScaleFactor(0.6)
            Text(caption).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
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
