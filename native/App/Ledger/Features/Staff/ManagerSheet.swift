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
    var levelOpen: Bool
}

struct ManagerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    @Binding var candidates: [Int]
    @State private var page: Page = .main
    @State private var tab: ManagerTab = .expectations

    @State private var talkRequest: HireRequest?

    enum Page: Equatable { case main, pay, staffing, candidate(Int), hireTalk(Int) }

    enum ManagerTab: String, CaseIterable, Hashable { case expectations = "Expectations", delivery = "Delivery" }

    var body: some View {
        Group {
            switch page {
            case .main: mainPage
            case .pay: payPage
            case .staffing: subpage { StaffingPlanView(companyID: companyID) }
            case .candidate(let id): candidatePage(id)
            case .hireTalk(let id): hireTalkPage(id)
            }
        }
        .environment(\.openHire, { (r: HireRequest) -> Void in
            talkRequest = r
            page = .hireTalk(r.personID)
        })
        .animation(MBMotion.fade, value: page)
        .mbSheetTitle("Manager")
    }

    private var summary: ManagerSheetSummary? {
        store.summary("manager.\(companyID)") { (e: GameEngine) -> ManagerSheetSummary in Self.build(e, companyID, store.levelOpen(.management)) }
    }

    private static func firstName(_ name: String) -> String { name.split(separator: " ").first.map(String.init) ?? "The manager" }

    private static func build(_ e: GameEngine, _ id: Int, _ levelOpen: Bool) -> ManagerSheetSummary {
        guard let co = e.state.company(id) else {
            return ManagerSheetSummary(exists: false, companyName: "", managerID: nil, managerName: "", firstName: "", face: nil, role: "", wage: 0, notice: nil,
                                       desk: nil, wrongType: false, advisory: false, fee: 0, levelOpen: levelOpen)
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
                                   fee: ManagerModel.searchFee(currency: cur), levelOpen: levelOpen)
    }

    @ViewBuilder private var mainPage: some View {
        if let s = summary, s.exists, let e = store.engine, let co = e.state.company(companyID) {
            let cur: Currency = e.currency(for: co)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if s.managerID != nil, let desk = s.desk { manage(s, desk, e, co, cur) } else if s.levelOpen { hire(s, e, co, cur) } else { locked(e) }
            }
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
        }
    }

    private func locked(_ e: GameEngine) -> some View {
        MBLockedCard(title: LevelGates.title(.management), requirement: LevelGates.lockLine(.management),
                     progress: LevelGates.progress(.management, e.state).fraction)
    }


    @ViewBuilder private var payPage: some View {
        if let mid = summary?.managerID {
            subpage {
                ContractDiscussionHost(companyID: companyID, personID: mid, startTopic: nil)
                    .environment(\.popupClose, { page = .main })
            }
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { page = .main }
        }
    }

    private func subpage<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button { page = .main } label: { Text("\u{2039} Manager") }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityLabel("Back to the manager")
            content().environment(\.mbHidesBack, true)
        }
        .transition(.opacity)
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
        MBSegmented(selection: $tab, items: ManagerTab.allCases, title: { $0.rawValue }, style: .tabs, label: "Manager pages", identifier: { "manager-tab-" + $0.rawValue.lowercased() })
        Group {
            switch tab {
            case .expectations: expectations(s, desk, co, cur)
            case .delivery: delivery(s, desk, cur)
            }
        }
        .transition(.opacity)
        .animation(MBMotion.fade, value: tab)
    }

    private func header(_ s: ManagerSheetSummary, _ desk: ManagerDesk, _ cur: Currency) -> some View {
        HStack(spacing: MB.Space.m) {
            SeatPortrait(personID: s.managerID, face: s.face, mood: desk.mood, size: .m)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(s.managerName).mbText(.screenTitle)
                HStack(spacing: MB.Space.xs) {
                    Text(s.role + " \u{00B7}").mbText(.caption)
                    MBMoney(amount: s.wage, currency: cur, role: .smallFigure, kind: .cost)
                    Text("a month").mbText(.caption)
                }
                Text("Skill \(Words.level(desk.skill, scale: .quality).lowercased()) \u{00B7} Mood \(Words.level(desk.mood, scale: .mood).lowercased())").mbText(.caption, color: MB.inkSoft)
                if s.wrongType { Text("Not the ideal type for this trade.").mbText(.caption, color: MB.caution) }
            }
            Spacer(minLength: 0)
        }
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

    private func expectations(_ s: ManagerSheetSummary, _ desk: ManagerDesk, _ co: Company, _ cur: Currency) -> some View {
        let cid: Int = co.id
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            section("Direction") { directionBlock(desk, cid) }
            section("Authority") { authorityBlock(desk, cid) }
            section("Weekly budget") { budgetBlock(desk, cid, cur) }
            section("Targets") { targetsBlock(desk, cid, cur) }
            VStack(spacing: MB.Space.s) {
                Button("Pay and bonus") { page = .pay }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("manager-pay-talk")
                replaceControl(s, co, cur)
            }
        }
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
            .padding(.horizontal, MB.Space.l)
            .mbCard(lift: .flat)
        }
    }

    private func budgetBlock(_ desk: ManagerDesk, _ cid: Int, _ cur: Currency) -> some View {
        let value = Binding<Double>(get: { desk.weeklyBudget }, set: { (v: Double) in
            _ = store.act { $0.setWeeklyBudget(companyID: cid, amount: v) }
        })
        let top: Double = max(desk.weeklyBudget * 10, desk.budgetStep * 100)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("New hires and purchases").mbText(.name)
                    Text("per week, in \(cur.country.currencySymbol)").mbText(.caption)
                }
                Spacer(minLength: MB.Space.s)
                MBStepper(value: value, range: 0...top, step: desk.budgetStep, label: "Weekly budget")
                    .accessibilityIdentifier("manager-budget-stepper")
            }
            MBProgressBar(fraction: desk.weeklyBudget > 0 ? desk.spent / desk.weeklyBudget : (desk.spent > 0 ? 1 : 0), tint: desk.budgetOnTrack ? MB.brass : MB.caution)
            Text("Used \(cur.amount(desk.spent)) this week \u{00B7} \(cur.amount(desk.left)) left").mbText(.caption)
                .accessibilityIdentifier("manager-budget-used")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
    }

    private func ratingText(_ v: Double) -> String { String(format: "%.1f", v) }

    private func targetsBlock(_ desk: ManagerDesk, _ cid: Int, _ cur: Currency) -> some View {
        let profit: ManagerDesk.Target? = desk.targets.first { $0.id == "profit" }
        let team: ManagerDesk.Target? = desk.targets.first { $0.id == "team" }
        let rating: ManagerDesk.Target? = desk.targets.first { $0.id == "rating" }
        return VStack(spacing: 0) {
            if let t = profit {
                MBRow(title: "Profit", subtitle: "a week") {
                    MBStepper(value: Binding<Double>(get: { t.target }, set: { (v: Double) in _ = store.act { $0.setProfitTarget(companyID: cid, amount: v) } }),
                              range: 0...max(t.target * 10, desk.budgetStep * 100), step: desk.budgetStep, label: "Profit target")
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
                    MBStepper(value: Binding<Double>(get: { t.target }, set: { (v: Double) in _ = store.act { $0.setRatingTarget(companyID: cid, rating: v) } }),
                              range: 1...5, step: 0.1, decimals: 1, label: "Rating target")
                }
                .accessibilityIdentifier("manager-target-rating")
            }
        }
        .padding(.horizontal, MB.Space.l)
        .mbCard(lift: .flat)
    }

    private func delivery(_ s: ManagerSheetSummary, _ desk: ManagerDesk, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(alignment: .center) {
                Text("This week vs your targets").mbText(.overline, color: MB.inkFaint)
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
            .padding(MB.Space.l)
            .mbCard(lift: .flat)
            if !desk.managerLine.isEmpty {
                Text("\u{201C}\(desk.managerLine)\u{201D}").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("manager-line")
            }
            section("What they did") { actions(desk, cur) }
            if !desk.asks.isEmpty { section("Asks you") { asks(desk, cur) } }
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
        return t.target > 0 ? max(0, t.now) / t.target : 1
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
        case "hire", "equipment": return MB.gain
        case "letgo": return MB.loss
        default: return MB.brass
        }
    }

    @ViewBuilder private func actions(_ desk: ManagerDesk, _ cur: Currency) -> some View {
        if desk.actions.isEmpty {
            Text("Nothing yet. Everything they do on their own shows here with its reason.").mbText(.body, color: MB.inkSoft)
        } else {
            VStack(spacing: 0) {
                ForEach(desk.actions) { (a: ManagerAction) in
                    HStack(alignment: .top, spacing: MB.Space.m) {
                        Circle().fill(tone(a.kind)).frame(width: MB.Space.s, height: MB.Space.s).padding(.top, MB.Space.snug)
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(a.title).mbText(.name).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: MB.Space.s)
                                if a.amount > 0 { Text(cur.amount(a.amount)).mbText(.rowFigure) }
                            }
                            if !a.reason.isEmpty { Text(a.reason.prefix(1).uppercased() + a.reason.dropFirst()).mbText(.caption).fixedSize(horizontal: false, vertical: true) }
                        }
                    }
                    .padding(.vertical, MB.Space.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("manager-action-\(a.id)")
                }
            }
        }
    }

    private func asks(_ desk: ManagerDesk, _ cur: Currency) -> some View {
        VStack(spacing: MB.Space.s) {
            ForEach(desk.asks) { (a: ManagerModel.Ask) in
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(a.title).mbText(.name)
                    Text(a.reason).mbText(.caption).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: MB.Space.s) {
                        Button("Approve") { _ = store.act { $0.answer(messageID: a.id, option: 0) } }
                            .buttonStyle(MBPrimaryButtonStyle(size: .small))
                            .accessibilityIdentifier("manager-ask-approve-\(a.id)")
                        Button("Not now") { _ = store.act { $0.answer(messageID: a.id, option: 1) } }
                            .buttonStyle(MBQuietButtonStyle())
                            .accessibilityIdentifier("manager-ask-decline-\(a.id)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MB.Space.l)
                .mbCard(lift: .flat)
            }
        }
    }

    @ViewBuilder private func replaceControl(_ s: ManagerSheetSummary, _ co: Company, _ cur: Currency) -> some View {
        let cid: Int = co.id
        let name: String = s.managerName
        let cname: String = s.companyName
        if s.advisory {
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
        let fee: String = cur.compact(s.fee)
        VStack(spacing: MB.Space.xs) {
            SeatPortrait(personID: nil, face: nil, mood: nil, size: .l)
            Text("Hire a \(s.role.lowercased())").mbText(.screenTitle)
            Text(s.companyName).mbText(.caption)
        }
        .frame(maxWidth: .infinity)
        Text("Runs \(s.companyName) day to day: hires, prices and stock. You set direction and budget. Check in on them or they slip.").mbText(.caption)
        Button(candidates.isEmpty ? "Search \u{00B7} \(fee)" : "Search again \u{00B7} \(fee)") {
            if let list = store.act({ $0.searchManagers(companyID: cid) }) ?? nil {
                candidates = list.map { $0.id }
                store.show("\(list.count.countText("candidate")) found. Search paid: \(fee).", tone: "n")
            } else {
                MBHaptics.play(.refuse)
                store.show("Not enough cash for the search (\(fee)).", tone: "warn")
            }
        }
        .buttonStyle(MBSecondaryButtonStyle(size: .small))
        .accessibilityIdentifier("manager-search")
        let people = candidates.compactMap { e.state.people[$0] }.filter { $0.employerID == 0 }
        CandidateHireList(people: people, emptyText: candidates.isEmpty ? "Run a search to see candidates." : "Everyone on the shortlist has taken another job. Search again.") { p in
            let facts = candidateFacts(e, p, s, cid)
            ManagerCandidateCard(person: p, currency: cur, role: facts.role, presents: facts.presents, ask: facts.ask, request: facts.request, onOpen: { page = .candidate(p.id) })
        }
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
        let request = HireRequest(post: .manager, companyID: cid, personID: p.id, roleTitle: s.role, joinsInPlace: true, onHired: { candidates = []; page = .main })
        return CandidateFacts(role: ManagerModel.typeTitles[p.str("mtype")] ?? s.role, presents: impression.prefix(1).uppercased() + String(impression.dropFirst()),
                              ask: p.value("ask").isNull ? market : p.num("ask"), request: request)
    }

    @ViewBuilder private func hireTalkPage(_ id: Int) -> some View {
        if let r = talkRequest, r.personID == id {
            subpage {
                HireTalkHost(companyID: companyID, personID: id, onHired: { (_: Int) -> Void in candidates = []; page = .main }, request: r)
                    .frame(minHeight: 520)
            }
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { page = .main }
        }
    }

    @ViewBuilder private func candidatePage(_ id: Int) -> some View {
        if let e = store.engine, let co = e.state.company(companyID), let p = e.state.people[id], let s = summary {
            let facts = candidateFacts(e, p, s, companyID)
            subpage {
                ManagerCandidateDetail(person: p, companyID: companyID, currency: e.currency(for: co), role: facts.role, presents: facts.presents, ask: facts.ask, request: facts.request)
            }
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { page = .main }
        }
    }
}
