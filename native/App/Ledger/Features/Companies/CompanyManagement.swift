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
    @State private var sheet: Sheet?
    @State private var showVacant = false
    @State private var managerCands: [Int] = []
    @State private var assistantCands: [Int] = []
    @State private var slotCands: [String: [Int]] = [:]

    enum Sheet: Identifiable, Hashable {
        case manager, assistant, slot(String)
        var id: String { switch self { case .manager: return "m"; case .assistant: return "a"; case .slot(let s): return "s:" + s } }
    }

    static func showsRoster(_ co: Company) -> Bool { co.type != "club" }

    static func scoreWord(_ s: Int) -> String { s >= 80 ? "excellent" : s >= 65 ? "good" : s >= 50 ? "acceptable" : s >= 35 ? "weak" : "poor" }

    var body: some View {
        thinList
        .mbSheet(item: $sheet, detent: .fit) { s in
            Group {
                switch s {
                case .manager: ManagerSheet(companyID: company.id, candidates: $managerCands)
                case .assistant: AssistantSheet(companyID: company.id, candidates: $assistantCands)
                case .slot(let id): TeamSlotSheet(companyID: company.id, slotID: id, candidates: Binding(get: { slotCands[id] ?? [] }, set: { slotCands[id] = $0 }))
                }
            }
            .environment(store)
        }
    }

    private func isOpenPost(_ n: OrgNode) -> Bool { n.row.name == nil && n.sheet != nil }

    private func thinNodes(_ cur: Currency) -> (shown: [OrgNode], hidden: [OrgNode]) {
        var shown: [OrgNode] = []
        var hidden: [OrgNode] = []
        for n in orgNodes(cur) {
            if n.id.hasPrefix("b:") && !showAll { continue }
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
        if node.isOwner {
            HStack(spacing: MB.Space.s) {
                ThinPersonRow(name: r.name, title: "Owner", note: node.ownerNote, chevron: false, roleKey: "owner", isYou: true)
                if let works = node.works, let toggle = node.toggleWorks { ownerToggle(works, toggle) }
            }
        } else if let target = node.sheet {
            Button { MBHaptics.play(.tick); sheet = target } label: {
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
        var sheet: Sheet?
        var isOwner = false
        var ownerNote = ""
        var works: Bool? = nil
        var toggleWorks: (() -> Void)? = nil
    }

    private var chainAbove: [ManagerModel.Boss] {
        engine.decisionChain(companyID: company.id).filter { $0.kind != "mgr" && $0.kind != "mdir" }
    }

    private static func scope(_ kind: String) -> String {
        switch kind {
        case "region": return "region"
        case "chainmgr", "ceo56": return "chain"
        default: return "group"
        }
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
        out.append(OrgNode(id: "you", row: ManagementRow(name: ProfileLocal.shared.shown(engine.state.player.name), role: "Owner", scope: "company", line: youLine), level: nil, sheet: nil, isOwner: true,
                           ownerNote: ownerNote, works: canWork ? working : nil, toggleWorks: canWork ? toggle : nil))
        for b in chainAbove.reversed() {
            let title: String = GameEngine.bossTitle(b.kind, trade: nil)
            let budget: Budget = Budget(rawValue: min(2, max(0, b.level))) ?? .tight
            let row = ManagementRow(name: b.name, role: title, scope: Self.scope(b.kind), line: "Budget \u{00B7} " + budget.title, wage: nil,
                                    face: engine.state.people[b.personID]?.faceKey)
            out.append(OrgNode(id: "b:" + b.kind + ":\(b.personID)", row: row, level: b.level, sheet: nil))
        }
        let mgrLevel: Int? = company.managerID != nil ? ManagerModel.budget(of: company).rawValue : nil
        out.append(OrgNode(id: "m", row: managerRow(cur), level: mgrLevel, sheet: .manager))
        out.append(OrgNode(id: "a", row: assistantRow(cur), level: nil, sheet: .assistant))
        for slot in engine.teamSlots(companyID: company.id) {
            let row: ManagementRow = TeamSlotSheet.row(slot, company: company, engine: engine, cur: cur)
            out.append(OrgNode(id: "s:" + slot.id, row: row, level: slot.personID != nil ? slot.level : nil, sheet: .slot(slot.id)))
        }
        return out
    }

    private func managerRow(_ cur: Currency) -> ManagementRow {
        let title = engine.tradeInfo(companyID: company.id).map { ManagerModel.title($0) } ?? "Manager"
        guard let mid = company.managerID, let m = engine.state.people[mid] else {
            return ManagementRow(name: nil, role: title, scope: "store",
                                 line: OwnerHours.works(company) ? "You run it yourself. Hire one to step back." : "No one runs it day to day. Hire one.",
                                 lineTint: OwnerHours.works(company) ? MB.inkFaint : MB.caution, wage: nil)
        }
        let notice = company.value("mgrNotice")
        if !notice.isNull {
            return ManagementRow(name: m.name, role: title, scope: "store", line: "Leaves on \(GameCalendar.dateString(week: notice["w"].int, dayOffset: 0)). Find a successor.",
                                 lineTint: MB.loss, wage: cur.short(engine.state.managerWage(ofBusiness: company.id)), face: m.faceKey)
        }
        var line = ""
        if let card = engine.managerScorecard(companyID: company.id) { line += "scorecard: \(Self.scoreWord(card.score))" }
        line += (line.isEmpty ? "" : " · ") + "budget \(ManagerModel.budget(of: company).title.lowercased())"
        if engine.state.managerProfitShare(ofBusiness: company.id) > 0 { line += " · \(Int(saturating: (engine.state.managerProfitShare(ofBusiness: company.id) * 100).rounded()))% profit share" }
        let weak = (engine.managerScorecard(companyID: company.id)?.score ?? 100) < 35
        return ManagementRow(name: m.name, role: title, scope: "store", line: line, lineTint: weak ? MB.caution : MB.inkFaint, wage: cur.short(engine.state.managerWage(ofBusiness: company.id)), face: m.faceKey)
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
                             lineTint: jobs.isEmpty ? MB.caution : MB.inkFaint, wage: cur.short(a["wage"].double), face: n.faceKey)
    }
}

struct ManagerCandidateChecks: View {
    @Environment(GameStore.self) var store
    var person: Person
    var companyID: Int
    var currency: Currency
    @State private var trialSeen: [String] = []
    @State private var said: [String: Double] = [:]

    private func comparison(_ key: String) -> String {
        let claimed: Double = person.value("q")[key].double
        let real: Double = person.value("stats")[key].double
        if real < claimed - 12 { return "weaker than the CV says" }
        if real > claimed + 12 { return "stronger than the CV says" }
        return "as the CV says"
    }

    private func answer(_ key: String) -> Double? {
        if let v = said[key] { return v }
        let recorded = person.value("q")[key]
        return recorded.isNull ? nil : recorded.double
    }

    private var questionsLeft: Int { max(0, 3 - ManagerModel.skillKeys.filter { answer($0.key) != nil }.count) }

    private func words(_ v: Double) -> String { v >= 80 ? "very strong" : v >= 65 ? "strong" : v >= 50 ? "solid" : v >= 35 ? "modest" : "weak" }

    private func ask(_ key: String, _ label: String) {
        let r: Double? = store.act { $0.interviewManager(personID: person.id, skill: key) } ?? nil
        if let r { said[key] = r; MBHaptics.play(.tick) } else { MBHaptics.play(.refuse); store.show("No questions left for this candidate.", tone: "warn") }
    }

    private var seenLines: [String] {
        let kept: [String] = person.value("trialObs").array.map { $0.string }
        return trialSeen.isEmpty ? kept : trialSeen
    }

    var body: some View {
        let checked = person.flag("ref")
        let fee = currency.scaledPrice(2500)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if !person.str("resume").isEmpty { Text(person.str("resume")).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            ForEach(Array(ManagerModel.skillKeys.enumerated()), id: \.offset) { _, k in
                if let v = answer(k.key) {
                    Text("\(k.label): " + (checked ? comparison(k.key) : "says they are \(words(v))")).mbText(.caption, color: MB.ink)
                }
            }
            ForEach(seenLines, id: \.self) { line in
                Text(line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            WrapRow {
                ForEach(Array(ManagerModel.skillKeys.enumerated()), id: \.offset) { _, k in
                    if answer(k.key) == nil && questionsLeft > 0 {
                        Button("Ask: \(k.label)") { ask(k.key, k.label) }.buttonStyle(MBQuietButtonStyle(textOnly: true))
                    }
                }
                if seenLines.isEmpty {
                    Button("Trial week") {
                        let r: [WorkLog.Observation]? = store.act { $0.startTrialWeek(personID: person.id, companyID: companyID) } ?? nil
                        if let r { trialSeen = r.map { $0.text }; store.show("The trial week is done: see how their work went.", tone: "n") }
                        else { MBHaptics.play(.refuse); store.show("Could not arrange a trial week: it was done already, or the company lacks the cash for a week's wage.", tone: "warn") }
                    }.buttonStyle(MBQuietButtonStyle(textOnly: true))
                }
                if !checked {
                    Button("References \u{00B7} \(currency.short(fee))") {
                        let ok = store.act { $0.checkManagerReferences(personID: person.id, companyID: companyID) } ?? false
                        if !ok { MBHaptics.play(.refuse) }
                        store.show(ok ? "References are in: you can see whether the CV holds. Paid \(currency.short(fee))." : "Not enough cash for the reference check (\(currency.short(fee))).", tone: ok ? "n" : "warn")
                    }.buttonStyle(MBQuietButtonStyle(textOnly: true))
                } else {
                    Text("References checked").mbText(.caption, color: MB.gain)
                }
            }
        }
    }
}

struct AssistantSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    @Binding var candidates: [Int]
    @State private var pending: PendingAction?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let e = store.engine, let co = e.state.company(companyID) {
                let cur = e.currency(for: co)
                let a = co.value("asst")
                if a["npc"].int != 0, let n = e.state.people[a["npc"].int] { manage(co, a, n, cur) } else { hire(e, co, cur) }
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-companyGone")
            }
        }
        .mbSheetTitle("Assistant manager")
        .mbConfirm($pending)
    }

    @ViewBuilder private func manage(_ co: Company, _ a: JSONValue, _ n: Person, _ cur: Currency) -> some View {
        let asstNote: String = "\(co.name) · works a full week and takes jobs off \(co.managerID == nil ? "your" : "the manager's") plate. They advise; you decide."
        PersonCard(name: n.name, role: "Assistant manager", scope: "store", note: asstNote, wage: cur.short(a["wage"].double), chevron: false, roleKey: "assistant-manager", face: n.faceKey)
        let picked: Int = a["duties"].array.count
        TeamGroup(title: "Jobs", trailing: {
            HStack(spacing: MB.Space.xs) {
                ForEach(0..<2, id: \.self) { i in
                    Capsule().fill(i < picked ? MB.brass : MB.hair).frame(width: 18, height: 4)
                }
                Text("\(picked) of 2").mbText(.caption, color: MB.inkSoft).padding(.leading, MB.Space.xs)
            }
        }) {
            ForEach(Array(ManagerModel.assistantDuties.enumerated()), id: \.offset) { _, d in
                let on: Bool = a["duties"].array.contains { $0.string == d.key }
                jobCard(co, n, d, on: on)
            }
            Text("Two jobs at most. Pick one, or swap by unticking another first.").mbText(.caption, color: MB.inkSoft)
        }
        letGo(co, a, n, cur)
    }

    private func jobCard(_ co: Company, _ n: Person, _ d: (key: String, title: String, text: String), on: Bool) -> some View {
        Button {
            let ok = store.act { $0.toggleAssistantDuty(companyID: co.id, duty: d.key) } ?? false
            store.show(ok ? (on ? "\(n.name) no longer looks after \(d.title.lowercased())." : "\(n.name) now looks after \(d.title.lowercased()).") : "Two jobs at most. Untick one first.", tone: ok ? "n" : "warn")
            MBHaptics.play(.select)
        } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(on ? .check : .minus, size: MB.Icon.m, color: on ? MB.brass : MB.inkFaint).frame(width: 36, height: 36).mbWell(radius: MB.Radius.control)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(d.title).mbText(.rowFigure, color: MB.ink)
                    Text(d.text).mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(tint: on ? MB.brass : nil)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func letGo(_ co: Company, _ a: JSONValue, _ n: Person, _ cur: Currency) -> some View {
        let first: String = n.name.split(separator: " ").first.map(String.init) ?? "them"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBIconView(.arrowRight, size: MB.Icon.m, color: MB.loss).frame(width: 34, height: 34).mbWell(radius: MB.Radius.control)
                Text("Let \(first) go").mbText(.cardFigure, color: MB.ink)
            }
            Text("About one month of pay (\(cur.short(a["wage"].double))) as notice. Their jobs go back to \(co.managerID == nil ? "you" : "the manager").")
                .mbText(.caption, color: MB.inkSoft)
            Button("Let \(first) go…") {
                pending = PendingAction(title: "Let \(n.name) go?", message: "About one month of pay (\(cur.short(a["wage"].double))) as notice. Their jobs go back to \(co.managerID == nil ? "you" : "the manager").",
                                        button: "Let go", destructive: true, tone: .danger, icon: "person.fill.xmark") {
                    store.act { $0.dismissAssistant(companyID: co.id) }
                    let gone = store.engine?.state.company(co.id)?.value("asst")["npc"].int ?? 0 == 0
                    store.show(gone ? "\(n.name) has left." : "They are still here.", tone: gone ? "n" : "warn"); MBHaptics.play(.refuse)
                }
            }
            .buttonStyle(MBNegativeButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(tint: MB.loss)
    }

    @ViewBuilder private func hire(_ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        let fee = cur.scaledPrice(2500)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Hire an assistant manager").mbText(.body, color: MB.ink)
            MBStatusPill(text: co.name + " · store", state: .mark)
        }
        Text("Works alongside the team and takes up to two jobs off \(co.managerID == nil ? "your" : "the manager's") plate: complaints and equipment. Paid more than a worker, less than a manager. They advise; you decide.")
            .mbText(.caption, color: MB.inkSoft)
        Button(candidates.isEmpty ? "Job ad · \(cur.short(fee))" : "New job ad · \(cur.short(fee))") {
            pending = PendingAction(title: "Place a job ad?", message: "Cost: \(cur.short(fee)). Benefit: a shortlist of applicants. Risk: none may suit.", button: "Pay \(cur.short(fee))", amount: fee, currency: cur, tone: .info, icon: "megaphone") {
                if let list = store.act({ $0.searchAssistants(companyID: co.id) }) ?? nil { candidates = list.map { $0.id }; MBHaptics.play(.tick); store.show("\(list.count) applicants. Job ad paid: \(cur.short(fee)).", tone: "n") }
                else { MBHaptics.play(.refuse); store.show("Not enough cash for the job ad (\(cur.short(fee))).", tone: "warn") }
            }
        }.buttonStyle(MBQuietButtonStyle(textOnly: true))
        let people = candidates.compactMap { e.state.people[$0] }.filter { $0.employerID == 0 }
        let auth: AppointmentAuthority = e.appointmentAuthority(companyID: co.id, role: "assistant manager")
        if let above = auth.needsConfirmationFrom {
            Text(above == .ceo ? "Needs confirmation from the CEO" : "Needs your confirmation")
                .mbText(.caption, color: MB.brass)
        }
        CandidateHireList(people: people, emptyText: candidates.isEmpty ? "Place a job ad to see applicants." : "Everyone has taken another job. Place a new ad.") { p in
            if let above = auth.needsConfirmationFrom {
                proposeRow(e, co, cur, p, above)
            } else {
                let request = HireRequest(post: .assistant, companyID: co.id, personID: p.id, roleTitle: "Assistant manager", onHired: { candidates = [] })
                CandidateHireRow(person: p, currency: cur, subtitle: CandidateClaims.line(e, p), market: e.goingRate(for: .assistant, companyID: co.id), request: request, roleKey: "assistant-manager")
            }
        }
    }

    private func proposeRow(_ e: GameEngine, _ co: Company, _ cur: Currency, _ p: Person, _ above: Delegation.Rank) -> some View {
        let wage: Double = e.goingRate(for: .assistant, companyID: co.id)
        let pid: Int = p.id
        let cid: Int = co.id
        let who: String = above == .ceo ? "the CEO" : "you"
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                MBThumbnail(kind: .person, key: "assistant-manager", size: 36, initials: p.name, face: p.faceKey)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(p.name).mbText(.rowFigure, color: MB.ink)
                    Text(CandidateClaims.line(e, p)).mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: 8)
                Text(cur.short(wage)).mbText(.rowFigure, color: MB.ink)
            }
            Button("Appoint (proposal to \(who))") {
                let ok: Bool = store.act { $0.proposeAssistantManager(companyID: cid, personID: pid, monthlyWage: wage) } ?? false
                if ok { MBHaptics.play(.tick); candidates = []; store.show("Proposal sent to \(who)", tone: "good") }
                else { MBHaptics.play(.refuse); store.show("A proposal for this post is already open, or the person is not free.", tone: "warn") }
            }.buttonStyle(MBQuietButtonStyle(textOnly: true))
        }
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
