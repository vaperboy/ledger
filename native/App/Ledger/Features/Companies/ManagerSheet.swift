import SwiftUI
import GameCore
import Countries
import Employees
import Finance
import Businesses
import Simulation

struct ManagerSheetSummary: ScreenSummary {
    struct Order: Equatable, Sendable {
        var key: String
        var title: String
        var value: String
        var detail: String
    }

    struct Voice: Equatable, Sendable {
        var traits: String
        var rows: [[String]]
        var verdict: String
    }

    struct Score: Equatable, Sendable {
        var score: Double
        var margin: Double
        var reputation: Int
        var quality: Int
        var fraud: Int
    }

    var exists: Bool
    var companyName: String
    var managerID: Int?
    var managerName: String
    var firstName: String
    var face: String?
    var typeLine: String
    var role: String
    var wage: Double
    var notice: Int?
    var orders: [Order]
    var voice: Voice?
    var quality: Double
    var score: Score?
    var wrongType: Bool
    var digest: [String]
    var reportedWeek: Int?
    var advisory: Bool
    var fee: Double
    var levelOpen: Bool
}

struct ManagerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    @Binding var candidates: [Int]
    @State private var page: Page = .orders
    @State private var tab: ManagerTab = .orders

    @State private var talkRequest: HireRequest?
    @Environment(\.sheetBodyHeight) private var sheetBodyHeight

    enum Page: Equatable { case orders, pay, staffing, candidate(Int), hireTalk(Int) }

    enum ManagerTab: String, CaseIterable, Hashable { case orders = "Orders", results = "Results" }

    var body: some View {
        Group {
            switch page {
            case .orders: ordersPage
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

    private static func scoreWord(_ s: Int) -> String { s >= 80 ? "excellent" : s >= 65 ? "good" : s >= 50 ? "acceptable" : s >= 35 ? "weak" : "poor" }

    private static func firstName(_ name: String) -> String { name.split(separator: " ").first.map(String.init) ?? "The manager" }

    private static func build(_ e: GameEngine, _ id: Int, _ levelOpen: Bool) -> ManagerSheetSummary {
        guard let co = e.state.company(id) else {
            return ManagerSheetSummary(exists: false, companyName: "", managerID: nil, managerName: "", firstName: "", face: nil, typeLine: "", role: "", wage: 0, notice: nil, orders: [],
                                       voice: nil, quality: 0, score: nil, wrongType: false, digest: [], reportedWeek: nil, advisory: false, fee: 0, levelOpen: levelOpen)
        }
        let cur: Currency = e.currency(for: co)
        let bd = e.tradeInfo(companyID: id)
        let role: String = bd.map { ManagerModel.title($0) } ?? "Manager"
        let m: Person? = co.managerID.flatMap { e.state.people[$0] }
        let started: Int = co.value("mgrW0").isNull ? e.state.week : co.int("mgrW0")
        let months: Int = max(0, e.state.week - started) / 4
        let notice: JSONValue = co.value("mgrNotice")
        let fresh: [String] = co.value("mgrLog").array.map { (j: JSONValue) -> String in j["t"].string }
        let report: Message? = e.state.inbox.last(where: { (x: Message) -> Bool in x.companyID == id && x.title.hasSuffix(": what I did") })
        let reported: [String] = report.map { (r: Message) -> [String] in
            r.body.split(separator: "\n").map { String($0) }.filter { $0.hasPrefix("\u{2022}") }.map { String($0.dropFirst(2)) }
        } ?? []
        let orders: [ManagerSheetSummary.Order] = e.managerOrders(companyID: id).map { (o: ManagerModel.Order) -> ManagerSheetSummary.Order in
            ManagerSheetSummary.Order(key: o.key.rawValue, title: o.title, value: o.value, detail: o.detail)
        }
        let voice: ManagerSheetSummary.Voice? = e.managerVoiceCard(companyID: id).map { (vc) -> ManagerSheetSummary.Voice in
            ManagerSheetSummary.Voice(traits: vc.traits, rows: vc.rows.map { [$0.label, $0.word.capitalized] }, verdict: vc.verdict)
        }
        let score: ManagerSheetSummary.Score? = e.managerScorecard(companyID: id).map { (card) -> ManagerSheetSummary.Score in
            ManagerSheetSummary.Score(score: Double(card.score), margin: card.margin, reputation: Int(card.reputation), quality: Int(card.quality), fraud: Int(card.fraud))
        }
        let typeLine: String = m.map { (p: Person) -> String in
            "\(co.name) \u{00B7} age \(p.age) \u{00B7} \(String(format: "%g", p.num("exp"))) years of experience \u{00B7} \(months) month\(months == 1 ? "" : "s") in the job"
        } ?? ""
        return ManagerSheetSummary(exists: true, companyName: co.name, managerID: m?.id, managerName: m?.name ?? "", firstName: firstName(m?.name ?? ""),
                                   face: m?.faceKey, typeLine: typeLine, role: role, wage: e.state.managerWage(ofBusiness: co.id),
                                   notice: notice.isNull ? nil : notice["w"].int, orders: orders, voice: voice, quality: e.managerQuality(companyID: id), score: score,
                                   wrongType: m.map { (p: Person) -> Bool in bd.map { p.str("mtype") != $0.managerType } ?? false } ?? false,
                                   digest: fresh.isEmpty ? reported : fresh, reportedWeek: fresh.isEmpty ? report?.week : nil,
                                   advisory: !(e.boardKey(companyID: id).map { (k: String) -> Bool in e.boardIsActive(key: k) } ?? false), fee: ManagerModel.searchFee(currency: cur), levelOpen: levelOpen)
    }

    @ViewBuilder private var ordersPage: some View {
        if let s = summary, s.exists, let e = store.engine, let co = e.state.company(companyID) {
            let cur: Currency = e.currency(for: co)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if s.managerID != nil { manage(s, e, co, cur) } else if s.levelOpen { hire(s, e, co, cur) } else { locked(e) }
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
                    .environment(\.popupClose, { page = .orders })
                    .frame(height: talkHeight)
            }
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { page = .orders }
        }
    }

    private var talkHeight: CGFloat { max(360, (sheetBodyHeight ?? 640) - Self.backRowHeight) }

    private static let backRowHeight: CGFloat = 56

    private func subpage<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button { page = .orders } label: { Text("\u{2039} Manager") }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityLabel("Back to the manager")
            content().environment(\.mbHidesBack, true)
        }
        .transition(.opacity)
    }

    @ViewBuilder private func manage(_ s: ManagerSheetSummary, _ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        VStack(spacing: MB.Space.xs) {
            SeatPortrait(personID: s.managerID, face: s.face, mood: nil, size: .l)
            Text(s.managerName).mbText(.screenTitle)
            Text(s.typeLine).mbText(.caption).multilineTextAlignment(.center)
            HStack(spacing: MB.Space.xs) {
                MBMoney(amount: s.wage, currency: cur, role: .cardFigure, kind: .cost)
                Text("a month").mbText(.caption)
            }
        }
        .frame(maxWidth: .infinity)
        if let w = s.notice {
            let date: String = GameCalendar.dateString(week: w, dayOffset: 0)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MBStatusPill(text: "Leaving \(date)", state: .bad)
                Text("\(s.firstName) leaves on \(date). Hire a successor before then and they will hand over.").mbText(.body, color: MB.caution)
                SuccessorSection(engine: e, company: co)
            }
        }
        MBSegmented(selection: $tab, items: ManagerTab.allCases, title: { $0.rawValue }, style: .tabs, label: "Manager pages")
        Group {
            switch tab {
            case .orders: ordersList(s, co, cur)
            case .results: results(s, cur)
            }
        }
        .transition(.opacity)
        .animation(MBMotion.fade, value: tab)
    }

    private func ordersList(_ s: ManagerSheetSummary, _ co: Company, _ cur: Currency) -> some View {
        VStack(spacing: MB.Space.s) {
            ForEach(s.orders, id: \.key) { (o: ManagerSheetSummary.Order) in
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(o.title).mbText(.name)
                        Spacer(minLength: MB.Space.s)
                        Text(o.value).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.trailing)
                    }
                    if o.key != "budget" { Text(o.detail).mbText(.caption).fixedSize(horizontal: false, vertical: true) }
                    control(o.key, s, co, cur)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MB.Space.l)
                .mbCard(lift: .flat)
                .accessibilityIdentifier("manager-order-" + o.key)
            }
        }
    }

    @ViewBuilder private func control(_ key: String, _ s: ManagerSheetSummary, _ co: Company, _ cur: Currency) -> some View {
        switch key {
        case "direction": directionPicker(co)
        case "budget": budgetPicker(s, co, cur)
        case "headcount":
            Button("Staffing plan") { page = .staffing }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("manager-headcount")
        case "pay":
            Button("Talk about pay and bonus") { page = .pay }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("manager-pay-talk")
        default: replaceControl(s, co, cur)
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

    private func directionPicker(_ co: Company) -> some View {
        let current: ManagerModel.Direction? = ManagerModel.direction(of: co)
        let items: [ManagerModel.Direction?] = [nil] + ManagerModel.Direction.allCases.map { (d: ManagerModel.Direction) -> ManagerModel.Direction? in d }
        let cid: Int = co.id
        return MBSegmented(selection: Binding<ManagerModel.Direction?>(get: { current }, set: { (d: ManagerModel.Direction?) in
            guard let d else { return }
            _ = store.settle(store.act { $0.setDirection(companyID: cid, direction: d) }, "Direction: \(d.title).", same: "That direction is set already.")
        }), items: items, title: { Self.shortTitle($0) }, style: .tabs, label: "Direction")
    }

    private func budgetPicker(_ s: ManagerSheetSummary, _ co: Company, _ cur: Currency) -> some View {
        let b: Budget = ManagerModel.budget(of: co)
        let revenue: Double = ManagerModel.recentMonthlyRevenue(co)
        let cid: Int = co.id
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBSlider(value: Binding<Double>(get: { Double(b.rawValue) }, set: { (v: Double) in
                guard let pick = Budget(rawValue: Int(v.rounded())), pick != b else { return }
                _ = store.settle(store.act { $0.setManagerBudget(companyID: cid, budget: pick) }, "Budget: \(pick.title).", same: "That budget is set already.")
            }), range: 0...2, step: 1, marks: [MBSliderMark(value: 0, label: "Tight"), MBSliderMark(value: 1, label: "Normal"), MBSliderMark(value: 2, label: "Free")], label: "Budget")
            Text(Self.budgetLine(b, name: s.firstName, cur: cur, revenue: revenue)).mbText(.caption).fixedSize(horizontal: false, vertical: true)
        }
    }

    private static func budgetLine(_ b: Budget, name: String, cur: Currency, revenue: Double) -> String {
        switch b {
        case .tight:
            return "\(name) \(b.text): every purchase, hire and raise comes to you."
        case .normal:
            return "\(name) \(b.text): up to \(cur.short(b.spendLimit(cur, monthlyRevenue: revenue))) for one purchase or hire and \(cur.short(b.payLimit(cur, monthlyRevenue: revenue))) a month in extra pay. Above that it comes to you."
        case .free:
            return "\(name) \(b.text): no purchase, hire or raise is too big to settle without asking."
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
                store.show("\(name) has gone. Paid \(cur.display(sev)) in notice and severance. You run \(cname) yourself again.", tone: "n")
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
                case .voteFailed(let p)?: store.show("The co-owners voted it down: \(p)% of the shares were for it.", tone: "warn")
                case .blocked(let w)?: store.show("You asked recently. Try again in \(w) \(w == 1 ? "week" : "weeks").", tone: "warn")
                case .refused(let why)?: store.show(why, tone: "warn")
                case nil: break
                }
            }
        }
    }

    @ViewBuilder private func results(_ s: ManagerSheetSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("What they did this week").mbText(.name)
                    Spacer(minLength: MB.Space.s)
                    if let w = s.reportedWeek { Text("Reported " + GameCalendar.dateString(week: w, dayOffset: 0)).mbText(.caption) }
                }
                if s.digest.isEmpty {
                    Text("Nothing to report yet.").mbText(.body, color: MB.inkSoft).padding(.top, MB.Space.s)
                } else {
                    ForEach(Array(s.digest.prefix(6).enumerated()), id: \.offset) { _, line in
                        MBRow(title: line, leading: { MBPortrait(face: s.face.map { MBArtKey.face($0) }, name: s.managerName, mood: nil, size: .xs, label: s.managerName) })
                    }
                }
            }
            if let vc = s.voice {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(vc.traits).mbText(.caption)
                    ForEach(vc.rows, id: \.self) { (r: [String]) in
                        MBRow(title: r.first ?? "", trailing: { Text(r.last ?? "").mbText(.caption, color: MB.inkSoft) })
                    }
                    Text("\u{201C}\(vc.verdict)\u{201D}").mbText(.body, color: MB.inkSoft)
                }
            }
            MBRow(title: "Overall results") {
                Text(s.score.map { (c: ManagerSheetSummary.Score) -> String in Self.scoreWord(Int(c.score)).capitalized } ?? Words.level(s.quality * 100, scale: .quality))
                    .mbText(.rowFigure, color: s.score.map { (c: ManagerSheetSummary.Score) -> Color in c.score < 35 ? MB.loss : c.score >= 65 ? MB.gain : MB.ink } ?? MB.ink)
            }
            if let card = s.score {
                let tiles: [(String, String, Color)] = [
                    ("Margin, 3 months", NumberStyle.home.percentPoints(card.margin * 100, decimals: 0), MB.change(card.margin)),
                    ("Reputation", StandingWords.reputation(Double(card.reputation)), MB.ink),
                    ("Quality", StandingWords.reputation(Double(card.quality)), MB.ink),
                ]
                LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.s), GridItem(.flexible())], spacing: MB.Space.s) {
                    ForEach(tiles, id: \.0) { (t: (String, String, Color)) in
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(t.0).mbText(.caption)
                            Text(t.1).mbText(.name, color: t.2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(MB.Space.m)
                        .mbWell()
                    }
                }
                if card.fraud > 0 { Text("Fraud was found under this manager.").mbText(.caption, color: MB.loss) }
            }
            if s.wrongType { Text("Not the ideal type for this trade.").mbText(.caption, color: MB.caution) }
        }
    }

    @ViewBuilder private func hire(_ s: ManagerSheetSummary, _ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        let cid: Int = co.id
        let fee: String = cur.short(s.fee)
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
        let request = HireRequest(post: .manager, companyID: cid, personID: p.id, roleTitle: s.role, joinsInPlace: true, onHired: { candidates = []; page = .orders })
        return CandidateFacts(role: ManagerModel.typeTitles[p.str("mtype")] ?? s.role, presents: impression.prefix(1).uppercased() + String(impression.dropFirst()),
                              ask: p.value("ask").isNull ? market : p.num("ask"), request: request)
    }

    @ViewBuilder private func hireTalkPage(_ id: Int) -> some View {
        if let r = talkRequest, r.personID == id {
            subpage {
                HireTalkHost(companyID: companyID, personID: id, onHired: { (_: Int) -> Void in candidates = []; page = .orders }, request: r)
                    .frame(height: talkHeight)
            }
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { page = .orders }
        }
    }

    @ViewBuilder private func candidatePage(_ id: Int) -> some View {
        if let e = store.engine, let co = e.state.company(companyID), let p = e.state.people[id], let s = summary {
            let facts = candidateFacts(e, p, s, companyID)
            subpage {
                ManagerCandidateDetail(person: p, companyID: companyID, currency: e.currency(for: co), role: facts.role, presents: facts.presents, ask: facts.ask, request: facts.request)
            }
        } else {
            Color.clear.frame(width: 0, height: 0).onAppear { page = .orders }
        }
    }
}
