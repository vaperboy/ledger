import SwiftUI
import GameCore
import Countries
import Employees
import Finance
import Businesses
import Simulation

struct CompanyManagement: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var showAll: Bool = false
    @State private var assistantOpen = false
    @State private var showVacant = false
    @State private var assistantCands: [Int] = []

    nonisolated static func showsRoster(_ co: Company) -> Bool { co.type != "club" }

    var body: some View {
        thinList
            .navigationDestination(isPresented: $assistantOpen) {
                AssistantPage(companyID: company.id, candidates: $assistantCands)
                    .environment(store)
            }
    }

    private func isOpenPost(_ n: OrgNode) -> Bool { n.row.name == nil && n.assistant }

    private func thinNodes(_ cur: Currency) -> (shown: [OrgNode], hidden: [OrgNode]) {
        var shown: [OrgNode] = []
        var hidden: [OrgNode] = []
        for n in orgNodes(cur) {
            if showAll || n.id == "you" || n.id == "m" || !isOpenPost(n) { shown.append(n) } else { hidden.append(n) }
        }
        return (shown, hidden)
    }

    @ViewBuilder private var thinList: some View {
        let cur: Currency = engine.currency(for: company)
        let nodes = thinNodes(cur)
        let rows: [OrgNode] = nodes.shown + (showVacant ? nodes.hidden : [])
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { (n: Int, node: OrgNode) -> AnyView in
                AnyView(VStack(spacing: 0) {
                    if n > 0 { PersonRowRule() }
                    thinRow(node)
                })
            }
            if !nodes.hidden.isEmpty {
                Button { MBHaptics.play(.tick); withAnimation(MBMotion.fade) { showVacant.toggle() } } label: {
                    Text(showVacant ? "Hide other posts" : "Other posts (\(nodes.hidden.count) open) \u{203A}")
                        .mbText(.caption, color: MB.brass).frame(maxWidth: .infinity, alignment: .trailing).frame(minHeight: 44)
                }.buttonStyle(MBPressStyle())
            }
        }
    }

    @ViewBuilder private func thinRow(_ node: OrgNode) -> some View {
        let r: ManagementRow = node.row
        let open: Bool = r.name == nil
        let tinted: Bool = r.lineTint != MB.inkFaint
        if node.id == "m" {
            ManagerHomeRow(companyID: company.id)
        } else if node.isOwner {
            HStack(spacing: MB.Space.s) {
                ThinPersonRow(name: r.name, title: "Owner", note: node.ownerNote, chevron: false, roleKey: "owner", isYou: true)
                if let works = node.works, let toggle = node.toggleWorks { ownerToggle(works, toggle) }
            }
        } else if node.assistant {
            Button { MBHaptics.play(.tick); assistantOpen = true } label: {
                ThinPersonRow(name: r.name, title: r.role, note: open ? "" : (tinted ? r.line : ""), noteTint: r.lineTint, wage: r.wage, cue: open ? "Appoint" : nil, chevron: !open, roleKey: r.role, face: r.face)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("mgmt-row-" + node.id)
        } else {
            ThinPersonRow(name: r.name, title: r.role, chevron: false, roleKey: r.role, face: r.face)
        }
    }

    private func ownerToggle(_ works: Bool, _ toggle: @escaping () -> Void) -> some View {
        Button { toggle() } label: {
            HStack(spacing: MB.Space.xs) {
                MBIconView(works ? .check : .close, size: MB.Icon.s, color: works ? MB.gain : MB.inkFaint)
                Text(works ? "Works here" : "Not here").mbText(.caption, color: works ? MB.ink : MB.inkSoft)
            }
            .padding(.horizontal, MB.Space.s).frame(minHeight: 44)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(works ? "You work here. Tap to step out." : "You do not work here. Tap to step in.")
    }

    fileprivate struct OrgNode: Identifiable {
        var id: String
        var row: ManagementRow
        var level: Int?
        var assistant = false
        var isOwner = false
        var ownerNote = ""
        var works: Bool? = nil
        var toggleWorks: (() -> Void)? = nil
    }

    private func orgNodes(_ cur: Currency) -> [OrgNode] {
        var out: [OrgNode] = []
        let managerName: String? = company.managerID.flatMap { (id: Int) -> String? in engine.state.people[id]?.name }
        let crewRuns: Bool = OwnerHours.crewRuns(company)
        let youLine: String = managerName != nil ? "Final say on anything above the budget you set." : crewRuns ? "The team covers the work, so you are free." : OwnerHours.works(company) ? "Runs it day to day." : "Final say on anything above the budget you set."
        let ownerNote: String = managerName.map { (n: String) -> String in "Run by " + n } ?? (crewRuns ? "Team runs it" : (OwnerHours.works(company) ? "works here" : ""))
        let canWork: Bool = company.managerID == nil && !crewRuns
        let working: Bool = OwnerHours.works(company)
        let cid: Int = company.id
        let toggle: () -> Void = {
            MBHaptics.play(.tick)
            store.settle(store.act { $0.setWorksHere(companyID: cid, works: !working) }, working ? "You no longer work here." : "You work here again.")
        }
        out.append(OrgNode(id: "you", row: ManagementRow(name: ProfileLocal.shared.shown(engine.state.player.name), role: "Owner", scope: "company", line: youLine), level: nil, isOwner: true,
                           ownerNote: ownerNote, works: canWork ? working : nil, toggleWorks: canWork ? toggle : nil))
        out.append(OrgNode(id: "m", row: ManagementRow(name: nil, role: "Manager", scope: "store", line: ""), level: nil))
        if engine.showsAssistantManager(companyID: company.id) {
            out.append(OrgNode(id: "a", row: assistantRow(cur), level: nil, assistant: true))
        }
        return out
    }

    private func assistantRow(_ cur: Currency) -> ManagementRow {
        let a = company.value("asst")
        guard a["npc"].int != 0, let n = engine.state.people[a["npc"].int] else {
            return ManagementRow(name: nil, role: "Assistant manager", scope: "store",
                                 line: "Optional: takes up to two jobs off \(company.managerID == nil ? "your" : "the manager's") plate.", wage: nil)
        }
        let jobs = a["duties"].array.compactMap { d in ManagerModel.assistantDuties.first { $0.key == d.string }?.title.lowercased() }
        return ManagementRow(name: n.name, role: "Assistant manager", scope: "store",
                             line: jobs.isEmpty ? "No jobs picked yet: pick up to two." : "Looks after " + jobs.joined(separator: " and "),
                             lineTint: jobs.isEmpty ? MB.caution : MB.inkFaint, wage: cur.compact(a["wage"].double), face: n.faceKey)
    }
}

struct AssistantPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    @Binding var candidates: [Int]
    @State private var step: Step = .main
    @State private var index = 0
    @State private var adFailed = false
    @State private var talkRequest: HireRequest?

    enum Step: Equatable { case main, ad, applicants, letGo }

    private struct Voice {
        var subject: String
        var object: String
        var possessive: String

        static func of(_ p: Person?, country: String) -> Voice {
            guard let p else { return Voice(subject: "they", object: "them", possessive: "their") }
            return FaceTraits.of(p, countryCode: country).gender == "F" ? Voice(subject: "she", object: "her", possessive: "her")
                : Voice(subject: "he", object: "him", possessive: "his")
        }
    }

    var body: some View {
        MBScroll(lazy: false) {
            if let e = store.engine, let co = e.state.company(companyID) {
                VStack(alignment: .leading, spacing: MB.Space.l) { content(e, co) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, MB.Space.xl)
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .accessibilityIdentifier("empty-companyGone")
            }
        }
        .mbScreen(title: title, subtitle: subtitle)
        .mbBack(step == .main ? nil : { step = .main })
        .modifier(CompanyColours(companyID: companyID))
        .swipeBackEnabled(canStep: { step != .main }, step: { step = .main })
        .navigationDestination(item: $talkRequest) { (r: HireRequest) in
            HireTalkHost(companyID: companyID, personID: r.personID, onHired: { (_: Int) -> Void in hired() }, request: r)
                .modifier(CompanyColours(companyID: companyID))
                .environment(store)
        }
    }

    private func hired() {
        talkRequest = nil
        candidates = []
        step = .main
    }

    private var assistant: Person? {
        guard let e = store.engine, let co = e.state.company(companyID) else { return nil }
        return e.state.people[co.value("asst")["npc"].int]
    }

    private var title: String {
        switch step {
        case .ad: return "Job ad"
        case .applicants: return "Applicants"
        case .letGo: return "Let \(first(assistant?.name)) go"
        case .main: return assistant?.name ?? "Assistant manager"
        }
    }

    private var subtitle: String {
        if step == .main && assistant == nil { return store.engine?.state.company(companyID)?.name ?? "" }
        return "Assistant manager"
    }

    private func first(_ name: String?) -> String { name?.split(separator: " ").first.map(String.init) ?? "them" }

    private func manager(_ e: GameEngine, _ co: Company) -> Person? { co.managerID.flatMap { (id: Int) -> Person? in e.state.people[id] } }

    private func people(_ e: GameEngine) -> [Person] { candidates.compactMap { e.state.people[$0] }.filter { $0.employerID == 0 } }

    @ViewBuilder private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        if let n = assistant {
            if step == .letGo { letGo(e, co, n, cur) } else { jobs(e, co, n, cur) }
        } else if let m = waiting(e) {
            waitingCut(e, co, m, cur)
        } else {
            switch step {
            case .ad: ad(e, co, cur)
            case .applicants: applicants(e, co, cur)
            default:
                if !e.showsAssistantManager(companyID: companyID) { Color.clear.onAppear { dismiss() } }
                else if !candidates.isEmpty && people(e).isEmpty { allTaken(cur) }
                else { start(e, co, cur) }
            }
        }
    }

    private func hero(_ face: String?, _ name: String, next: (face: String?, name: String)? = nil, speaker: String = "", words: String = "") -> some View {
        ZStack(alignment: .bottom) {
            MBArt(.file("backdrop.screen.library.tall"))
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .clipped()
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .accessibilityHidden(true)
            HStack(alignment: .bottom, spacing: MB.Space.s) {
                if let face {
                    PersonCutout(key: .face(face), name: name, height: 260)
                }
                if let next, let other = next.face {
                    PersonCutout(key: .face(other), name: next.name, height: 200)
                        .frame(maxWidth: 110)
                }
                if !words.isEmpty {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(speaker).mbText(.caption, color: MB.inkSoft)
                        Text(words).mbText(.body, color: MB.ink)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .mbCard()
                    .frame(maxWidth: 160)
                    .padding(.bottom, MB.Space.xxl * 3)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .padding(.horizontal, -MB.Space.page)
    }

    @ViewBuilder private func start(_ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        let boss: Person? = manager(e, co)
        let bossName: String = first(boss?.name)
        let wage: Double = e.assistantWage(companyID: co.id)
        let managerWage: Double = boss == nil ? 0 : e.state.managerWage(ofBusiness: co.id)
        let fee: Double = cur.scaledPrice(2500)
        hero(boss?.faceKey, boss?.name ?? "", speaker: boss == nil ? "" : bossName + ", your manager", words: boss == nil ? "" : "I could use a hand here.")
        MBPageHead(title: boss == nil ? "\(co.name) has no assistant" : "Your manager \(bossName) has no assistant",
                   line: "An assistant manager takes up to two jobs off \(boss == nil ? "you" : Voice.of(boss, country: co.countryCode).object). They advise, you decide.")
        MBFactRow(facts: [
            MBPageFact(value: MBFullMoney.text(wage, cur), label: managerWage > wage ? "a month, less than \(bossName) gets" : "a month"),
            MBPageFact(value: "2 jobs", label: "at most, you pick them"),
            MBPageFact(value: "Full time", label: "every week"),
        ])
        primary(people(e).isEmpty ? "Find an assistant \u{00B7} \(MBFullMoney.text(fee, cur))" : "See the applicants", "assistant-find") {
            step = people(e).isEmpty ? .ad : .applicants
        }
        VStack(spacing: 0) {
            MBPageRow(icon: .list, title: "Jobs they can do", detail: "Customer complaints, insurance, equipment and stock", id: "assistant-jobs")
            MBPageRow(icon: .team, title: "Applicants", value: people(e).isEmpty ? "None until you place an ad" : people(e).count.countText("person", plural: "people"),
                      id: "assistant-applicants", action: people(e).isEmpty ? nil : { step = .applicants })
        }
    }

    private func primary(_ title: String, _ id: String, _ action: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.tick); action() } label: { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier(id)
    }

    private func quiet(_ title: String, _ id: String, _ action: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.tick); action() } label: { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .accessibilityIdentifier(id)
    }

    @ViewBuilder private func ad(_ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        let boss: Person? = manager(e, co)
        let wage: Double = e.assistantWage(companyID: co.id)
        let fee: Double = cur.scaledPrice(2500)
        let help: String = boss.map { "Help our manager \(first($0.name)) with two of \(Voice.of($0, country: co.countryCode).possessive) jobs." } ?? "Help the owner with two jobs."
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                LogoTile(logoID: e.companyLogoID(companyID: co.id), tradeID: co.type, hue: e.companyStyle(companyID: co.id).theme, mark: "", size: 48)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(co.name).mbText(.name, color: MB.ink)
                    Text("\(e.tradeName(co)) in \(e.cityName(co))").mbText(.caption, color: MB.inkSoft)
                }
            }
            Text("We are looking for an assistant manager").mbText(.cardTitle, color: MB.ink)
            Text("\u{201C}\(help) Full time, \(MBFullMoney.text(wage, cur)) a month.\u{201D}").mbText(.body, color: MB.inkSoft)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        MBPageHead(title: "Place this job ad?")
        MBFigureList(rows: [
            MBFigureItem(label: "It costs", value: MBFullMoney.text(fee, cur)),
            MBFigureItem(label: "You get", value: "3 applicants"),
            MBFigureItem(label: "What can go wrong", value: "None may suit", tint: MB.caution),
        ], identifier: "assistant-ad")
        if adFailed { noMoney(fee, cur) }
        primary("Pay \(MBFullMoney.text(fee, cur))", "assistant-pay") { placeAd() }
        quiet("Not now", "assistant-not-now") { step = .main }
    }

    private func noMoney(_ fee: Double, _ cur: Currency) -> some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(.warning, size: MB.Icon.m, color: MB.loss)
            Text("Not enough money for the ad. It costs \(MBFullMoney.text(fee, cur)).").mbText(.body, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("assistant-no-money")
    }

    private func placeAd() {
        if let list = store.act({ $0.searchAssistants(companyID: companyID) }) ?? nil {
            candidates = list.map { $0.id }
            index = 0
            adFailed = false
            step = .applicants
        } else {
            MBHaptics.play(.refuse)
            adFailed = true
        }
    }

    @ViewBuilder private func allTaken(_ cur: Currency) -> some View {
        let fee: Double = cur.scaledPrice(2500)
        MBPageHead(title: "Everyone has taken another job", line: "Your applicants are gone. A new ad brings three more.")
        primary("New job ad \u{00B7} \(MBFullMoney.text(fee, cur))", "assistant-new-ad") { placeAd() }
        if adFailed { noMoney(fee, cur) }
    }

    @ViewBuilder private func applicants(_ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        let list: [Person] = people(e)
        if list.isEmpty {
            allTaken(cur)
        } else {
            applicant(e, co, cur, list, list[index % list.count])
        }
    }

    @ViewBuilder private func applicant(_ e: GameEngine, _ co: Company, _ cur: Currency, _ list: [Person], _ p: Person) -> some View {
        let next: Person? = list.count > 1 ? list[(index + 1) % list.count] : nil
        let boss: Person? = manager(e, co)
        let voice: Voice = Voice.of(p, country: co.countryCode)
        let managed: Bool = e.appointmentAuthority(companyID: co.id, role: "assistant manager").needsConfirmationFrom != nil
        let market: Double = e.goingRate(for: .assistant, companyID: co.id)
        let wage: Double = managed ? e.assistantWage(companyID: co.id) : (p.value("ask").isNull ? market : p.num("ask"))
        hero(p.faceKey, p.name, next: next.map { (face: $0.faceKey, name: $0.name) })
        HStack(alignment: .firstTextBaseline) {
            MBPageHead(title: p.name)
            if list.count > 1 {
                Button { MBHaptics.play(.select); index = (index + 1) % list.count } label: {
                    HStack(spacing: MB.Space.xs) {
                        Text("\(index % list.count + 1) of \(list.count)").mbText(.caption, color: MB.inkSoft)
                        MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
                    }
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("assistant-next-count")
            }
        }
        Text("Aged \(p.age). From \(voice.possessive) own CV, not checked.").mbText(.body, color: MB.inkSoft)
        MBFactRow(facts: facts(e, p, wage, cur, managed, voice))
        if managed {
            primary("Appoint \(first(p.name))", "assistant-appoint") { appoint(p) }
            HStack(alignment: .top, spacing: MB.Space.s) {
                MBIconView(.check, size: MB.Icon.s, color: MB.inkSoft)
                Text("This tap is your yes. \(first(boss?.name)) may not appoint anyone alone. \(voice.subject.capitalized) starts at once.")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        } else {
            primary("Offer \(first(p.name)) the job", "hire-talk-terms") {
                talkRequest = HireRequest(post: .assistant, companyID: co.id, personID: p.id, roleTitle: "Assistant manager")
            }
        }
        VStack(spacing: 0) {
            if let next {
                MBPageRow(icon: .team, title: "Next: \(next.name)", value: nextLine(e, next), id: "assistant-next") { index = (index + 1) % list.count }
            }
            MBPageRow(icon: .bell, title: "New job ad", value: MBFullMoney.text(cur.scaledPrice(2500), cur), id: "assistant-new-ad") {
                adFailed = false
                step = .ad
            }
        }
    }

    private func facts(_ e: GameEngine, _ p: Person, _ wage: Double, _ cur: Currency, _ managed: Bool, _ voice: Voice) -> [MBPageFact] {
        var out: [MBPageFact] = [MBPageFact(value: MBFullMoney.text(wage, cur), label: managed ? "a month" : "\(voice.subject) asks a month")]
        if let years = e.claimedExperienceYears(personID: p.id), years > 0 {
            out.append(MBPageFact(value: String(format: "%g", years) + (years == 1 ? " year" : " years"), label: "of work, by the CV"))
        }
        out.append(MBPageFact(value: Words.level(p.claimedSkill, scale: .quality), label: "at the work"))
        return out
    }

    private func nextLine(_ e: GameEngine, _ p: Person) -> String {
        let skill: String = Words.level(p.claimedSkill, scale: .quality)
        guard let years = e.claimedExperienceYears(personID: p.id), years > 0 else { return skill }
        return skill + ", " + String(format: "%g", years) + (years == 1 ? " year" : " years")
    }

    private func appoint(_ p: Person) {
        if store.act({ $0.appointAssistant(companyID: companyID, personID: p.id) }) ?? false {
            MBHaptics.play(.outcomeGood)
            candidates = []
            step = .main
        } else {
            MBHaptics.play(.refuse)
            store.show("\(p.name) is not free any more.", tone: "warn")
        }
    }

    private func waiting(_ e: GameEngine) -> Message? {
        e.state.messages.first { $0.companyID == companyID && $0.status == "open" && $0.actionID == Appointments.kind }
    }

    @ViewBuilder private func waitingCut(_ e: GameEngine, _ co: Company, _ m: Message, _ cur: Currency) -> some View {
        let data: JSONValue = m.value("data")
        let p: Person? = e.state.people[data["npc"].int]
        let weeks: Int = max(0, (m.expiresWeek ?? e.state.week) - e.state.week)
        let voice: Voice = Voice.of(p, country: co.countryCode)
        hero(p?.faceKey, p?.name ?? "")
        MBPageHead(title: "\(first(p?.name)) waits for your yes",
                   line: "\(first(manager(e, co)?.name)), your manager, asked you to appoint \(voice.object) at \(MBFullMoney.text(data["wage"].double, cur)) a month."
                       + (weeks > 0 ? " You have \(weeks == 1 ? "1 week" : "\(weeks) weeks")." : ""))
        HStack(spacing: MB.Space.m) {
            quiet("Say no", "assistant-say-no") { answer(m, 1) }
            primary("Yes, appoint", "assistant-say-yes") { answer(m, 0) }
        }
    }

    private func answer(_ m: Message, _ option: Int) {
        if !(store.act { $0.answer(messageID: m.id, option: option) } ?? false) {
            MBHaptics.play(.refuse)
            store.show("That could not be answered.", tone: "warn")
        }
        candidates = []
    }

    @ViewBuilder private func jobs(_ e: GameEngine, _ co: Company, _ n: Person, _ cur: Currency) -> some View {
        let a: JSONValue = co.value("asst")
        let picked: [String] = a["duties"].array.map { $0.string }
        let boss: Person? = manager(e, co)
        let voice: Voice = Voice.of(n, country: co.countryCode)
        let name: String = first(n.name)
        let off: String = boss.map { "\(first($0.name)), your manager" } ?? "you"
        let head: String = picked.isEmpty ? "What should \(name) do?" : picked.count == 1 ? "\(name) does one job now" : "\(name) does two jobs now"
        let line: String = picked.count >= 2 ? "Two is the most. To swap, turn one off first. \(boss.map { first($0.name) + " does the rest." } ?? "You do the rest.")"
            : "Pick up to two jobs. They come off \(off). \(voice.subject.capitalized) advises, you decide."
        let exit = e.assistantExit(companyID: co.id)
        hero(n.faceKey, n.name)
        MBPageHead(title: head, line: line)
        VStack(spacing: 0) {
            HStack(spacing: MB.Space.xs) {
                Text("Jobs").mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                ForEach(0..<2, id: \.self) { (i: Int) in
                    Capsule().fill(i < picked.count ? MB.brass : MB.hair).frame(width: 18, height: 4)
                }
                Text("\(picked.count) of 2").mbText(.caption, color: MB.inkSoft).padding(.leading, MB.Space.xs)
            }
            ForEach(Array(ManagerModel.assistantDuties.enumerated()), id: \.offset) { _, d in
                jobRow(n, d, on: picked.contains(d.key))
            }
            MBPageRow(icon: .tag, title: "\(voice.possessive.capitalized) pay", value: MBFullMoney.text(a["wage"].double, cur) + " a month, full time", id: "assistant-pay-row")
            MBPageRow(icon: .personMinus, title: "Let \(name) go", value: exit.map { "costs " + MBFullMoney.text($0.total, cur) } ?? "", danger: true,
                      id: "assistant-let-go") { step = .letGo }
        }
    }

    private func jobRow(_ n: Person, _ d: (key: String, title: String, text: String), on: Bool) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            HStack(spacing: MB.Space.m) {
                MBIconView(d.key == "comp" ? .feedback : d.key == "insure" ? .shield : .wrench, size: MB.Icon.m, color: MB.brass)
                    .mbSlotWell(radius: MB.Radius.control)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(d.title).mbText(.name, color: MB.ink)
                    Text(d.text).mbText(.caption, color: MB.inkSoft)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: Binding(get: { on }, set: { (_: Bool) in toggle(n, d.key) }), label: d.title)
                    .accessibilityIdentifier("assistant-duty-" + d.key)
            }
            .padding(.vertical, MB.Space.s)
        }
    }

    private func toggle(_ n: Person, _ duty: String) {
        if !(store.act { $0.toggleAssistantDuty(companyID: companyID, duty: duty) } ?? false) {
            MBHaptics.play(.refuse)
            store.show("Two is the most. Turn one off first.", tone: "warn")
        }
    }

    @ViewBuilder private func letGo(_ e: GameEngine, _ co: Company, _ n: Person, _ cur: Currency) -> some View {
        let voice: Voice = Voice.of(n, country: co.countryCode)
        let name: String = first(n.name)
        let count: Int = co.value("asst")["duties"].array.count
        let jobs: String = count == 1 ? "\(voice.possessive) job" : "\(voice.possessive) two jobs"
        let back: String = count == 0 ? "" : manager(e, co).map { " \(first($0.name)), your manager, gets \(jobs) back." } ?? " You get \(jobs) back."
        hero(n.faceKey, n.name)
        MBPageHead(title: "Let \(name) go?", line: "\(voice.subject.capitalized) leaves today." + back)
        if let exit = e.assistantExit(companyID: co.id) {
            MBBigFigure(value: MBFullMoney.text(exit.total, cur), caption: "you pay now, about one month")
            MBFigureList(rows: exitRows(exit, cur), identifier: "assistant-exit")
        }
        Button { dismissAssistant() } label: { Text("Let \(voice.object) go").frame(maxWidth: .infinity) }
            .buttonStyle(MBNegativeButtonStyle())
            .accessibilityIdentifier("assistant-let-go-confirm")
        quiet("Keep \(name)", "assistant-keep") { step = .main }
    }

    private func exitRows(_ exit: ManagerModel.AssistantExit, _ cur: Currency) -> [MBFigureItem] {
        var out: [MBFigureItem] = [MBFigureItem(label: "One last month of pay", value: MBFullMoney.text(exit.pay, cur))]
        if exit.employerTax > 0 { out.append(MBFigureItem(label: "The tax you pay on it", value: MBFullMoney.text(exit.employerTax, cur))) }
        return out
    }

    private func dismissAssistant() {
        store.act { $0.dismissAssistant(companyID: companyID) }
        MBHaptics.play(.refuse)
        step = .main
    }
}

struct ManagementRow {
    var name: String?
    var role: String
    var scope: String
    var line: String
    var lineTint: Color = MB.inkFaint
    var wage: String?
    var face: String? = nil
}
