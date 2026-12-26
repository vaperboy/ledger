import SwiftUI
import GameCore
import Businesses
import Simulation

struct StaffingPlanSummary: ScreenSummary {
    struct Seat: Equatable, Sendable {
        var id: Int
        var face: MBArtKey?
        var name: String
    }

    var exists: Bool
    var rows: [StaffingPlan.Row] = []
    var seats: [String: [Seat]] = [:]
    var usual: [String: Int] = [:]
    var fees: [String: Double] = [:]
    var trade: String = ""
    var rentsHomes = false
    var art: MBArtKey?
    var managerName: String?
    var managerFace: String?
    var managerAsks = false
    var nobodyYet = false
    var summer = true

    var posts: [StaffingPlan.Row] { rows.filter { $0.role != StaffingPlan.managerRole || $0.seasonal } }
    var open: [StaffingPlan.Row] { posts.filter { !$0.seasonal && $0.vacancies > 0 } }
    var openCount: Int { open.reduce(0) { $0 + $1.vacancies } }
    var headline: String { TeamWords.missing(open.map { (name: $0.roleName, count: $0.vacancies) }) }
    var openFee: Double { open.reduce(0) { $0 + (fees[$1.id] ?? 0) * Double($1.vacancies) } }

    var usualWords: String {
        let changed = posts.filter { !$0.seasonal && $0.ownerSet }
        if changed.isEmpty { return "The usual for " + TeamWords.a(trade.lowercased()) }
        if changed.count == posts.filter({ !$0.seasonal }).count { return "Your own numbers" }
        if changed.count == 1 { return "The usual, except \(TeamWords.plural(changed[0].roleName).lowercased())" }
        return "The usual, except \(changed.count) jobs"
    }

    func status(_ r: StaffingPlan.Row) -> String {
        var out: String
        if r.vacancies > 0 {
            out = (r.filled > 0 ? "\(r.filled) here, " : "") + "\(r.vacancies) missing"
            if r.weeksOpen > 0 { out += " for \(r.weeksOpen.countText("week"))" }
        } else {
            out = openCount > 0 ? "Nobody missing" : "\(r.filled) here"
        }
        if r.leaving > 0 { out += ", \(r.leaving) leaving" }
        return out
    }

    static func make(_ e: GameEngine, companyID id: Int) -> StaffingPlanSummary {
        guard let co = e.state.company(id) else { return StaffingPlanSummary(exists: false) }
        var s = StaffingPlanSummary(exists: true)
        s.rows = e.staffingPlan(companyID: id)
        for r in s.rows where r.role != StaffingPlan.managerRole {
            s.seats[r.id] = e.state.staff(of: co)
                .filter { (m) -> Bool in m.role == r.role && (!r.seasonal || !m.value("seas").isNull) }
                .map { (m) -> Seat in
                    let p = e.state.people[m.id]
                    return Seat(id: m.id, face: p?.faceKey.map { MBArtKey.face($0) }, name: p?.name ?? r.roleName)
                }
            s.fees[r.id] = e.findingFee(companyID: id, role: r.role, seasonal: r.seasonal)
            if r.ownerSet && !r.seasonal { s.usual[r.id] = e.usualHeadcount(companyID: id, role: r.role) }
        }
        let info = e.tradeInfo(companyID: id)
        s.trade = info?.name ?? "business like this"
        s.rentsHomes = info?.family == "rent"
        s.art = PerksSummary.hero(e, co)
        if let mid = co.managerID, let person = e.state.people[mid] {
            s.managerName = person.name
            s.managerFace = person.faceKey
            s.managerAsks = e.managerAsksBeforeHiring(companyID: id)
        }
        s.nobodyYet = e.state.staff(of: co).isEmpty && !s.rows.contains { $0.ownerSet }
        s.summer = e.staffingBusyMonths(companyID: id).allSatisfy { (5...9).contains($0) }
        return s
    }
}

struct StaffingPlanView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    var opensManager = false
    @State private var showManager = false
    @State private var hireRole: String?
    @State private var hiring = false

    private static let maxTarget = 30.0
    private static let seatLimit = 8

    var body: some View {
        let id: Int = companyID
        Group {
            if let s = store.summary("staffing.\(id)", { (e: GameEngine) -> StaffingPlanSummary in StaffingPlanSummary.make(e, companyID: id) }), s.exists {
                if s.rows.isEmpty { noPosts(s) } else { plan(s) }
            } else {
                gone
            }
        }
        .mbSheetTitle("Staffing plan")
        .navigationDestination(isPresented: $showManager) {
            ManagerPage(companyID: id)
        }
        .navigationDestination(isPresented: $hiring) {
            HireWorkersView(companyID: id, startRole: hireRole)
        }
    }

    private var gone: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            MBArt(.file("premises.office-medium.1"), contentMode: .fit)
                .frame(maxWidth: .infinity, minHeight: 180, maxHeight: 180)
                .saturation(0)
                .accessibilityHidden(true)
            PeopleHeadline(title: "This company is gone", line: "It was sold or closed, so there is no plan.")
            PeopleWideButton(title: "Go back", id: "staffing-back") { dismiss() }
        }
        .padding(.top, MB.Space.xxl)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("empty-companyGone")
    }

    private func noPosts(_ s: StaffingPlanSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let art = s.art { TeamPageArt(key: art) }
            PeopleHeadline(title: "This company needs no staff", line: s.rentsHomes ? "It rents out homes and runs by itself." : "It runs by itself.")
            PeopleWideButton(title: "Back to pay and hours", id: "staffing-back") { dismiss() }
        }
    }

    private func who(_ s: StaffingPlanSummary) -> String {
        guard let name = s.managerName else { return "You have no manager, so you hire people yourself." }
        let first: String = name.split(separator: " ").first.map(String.init) ?? name
        if s.nobodyYet && s.openCount > 0 { return "You have no staff yet. Hire the first one yourself." }
        guard let e = store.engine, let co = e.state.company(companyID) else { return "" }
        let currency = e.currency(for: co)
        let pronoun: PeoplePronoun = PeoplePronoun.of(face: s.managerFace, name: name)
        if s.openCount > 0 {
            let start: String = s.managerAsks ? "\(first) asks you before \(pronoun.subject) hires." : "\(first) is looking."
            return start + " " + TeamWords.finding(s.openCount, fee: currency.amount(s.openFee))
        }
        guard let row = s.posts.first(where: { !$0.seasonal }), let fee = s.fees[row.id] else { return "" }
        let what: String = s.managerAsks ? "asks you before hiring a new one" : "finds a new one"
        return "If \(TeamWords.a(row.roleName.lowercased())) leaves, \(first) \(what). That costs \(currency.amount(fee)), once."
    }

    private func plan(_ s: StaffingPlanSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            PeopleHeadline(title: s.headline, line: who(s))
            if let first = s.open.first, s.managerName == nil || s.nobodyYet {
                PeopleWideButton(title: "Hire \(TeamWords.a(first.roleName.lowercased()))", id: "staffing-hire") {
                    hireRole = first.role
                    hiring = true
                }
            }
            VStack(spacing: 0) {
                if s.managerName != nil || s.rows.contains(where: { $0.role == StaffingPlan.managerRole && !$0.seasonal }) {
                    MBHairline()
                    managerRow(s)
                }
            }
            if !s.posts.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("How many of each").mbText(.name)
                            Spacer(minLength: MB.Space.s)
                            Text(s.usualWords).mbText(.caption, color: MB.inkSoft)
                        }
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text("How many of each").mbText(.name)
                            Text(s.usualWords).mbText(.caption, color: MB.inkSoft)
                        }
                    }
                    .padding(.bottom, MB.Space.m)
                    ForEach(s.posts, id: \.id) { (r: StaffingPlan.Row) in
                        MBHairline()
                        row(r, s)
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("staffing-row-" + r.id)
                    }
                }
            }
        }
    }

    @ViewBuilder private func managerRow(_ s: StaffingPlanSummary) -> some View {
        if let name = s.managerName {
            let first: String = name.split(separator: " ").first.map(String.init) ?? name
            let owner: String = PeoplePronoun.of(face: s.managerFace, name: name).owner
            let face = MBPortrait(face: s.managerFace.map { MBArtKey.face($0) }, name: name, mood: nil, size: .m, label: name, ring: .none)
            if opensManager {
                Button { MBHaptics.play(.tick); showManager = true } label: {
                    TeamRow(title: "Manager", note: "\(first) has this job. Tap to see \(owner) page.", chevron: 0) { face }
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("staffing-manager")
            } else {
                TeamRow(title: "Manager", note: "\(first) has this job.") { face }
                    .accessibilityElement(children: .combine)
            }
        } else {
            HStack(spacing: MB.Space.m) {
                DashedPlace()
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Manager").mbText(.name)
                    Text("Nobody has this job").mbText(.caption, color: MB.caution)
                }
                Spacer(minLength: MB.Space.s)
                if opensManager {
                    Button("Hire") { showManager = true }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .mbFixedUnlessLarge()
                        .accessibilityIdentifier("staffing-manager")
                }
            }
            .padding(.vertical, MB.Space.m)
        }
    }

    private func row(_ r: StaffingPlan.Row, _ s: StaffingPlanSummary) -> some View {
        let title: String = r.seasonal
            ? "Extra \(TeamWords.plural(r.roleName).lowercased()) in \(s.summer ? "summer" : "busy months")"
            : (r.target > 1 || r.filled > 1 ? TeamWords.plural(r.roleName) : r.roleName)
        let target = Binding<Double>(get: { Double(r.target) }, set: { (v: Double) in setTarget(r, Int(v)) })
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.name)
                    if r.seasonal {
                        Text("Only for the busy months").mbText(.caption, color: MB.inkSoft)
                    } else {
                        Text(s.status(r)).mbText(.caption, color: r.vacancies > 0 || r.leaving > 0 ? MB.caution : MB.inkSoft)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: target, range: 0...Self.maxTarget, label: title)
            }
            if !r.seasonal || r.filled > 0 { strip(r, s) }
            if r.ownerSet, let usual = s.usual[r.id] {
                VStack(alignment: .trailing, spacing: 0) {
                    Text("You chose \(r.target)").mbText(.caption, color: MB.inkSoft)
                    Button("Back to the usual \(usual)") { resetTarget(r) }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            } else if r.ownerSet {
                Button("Back to the usual number") { resetTarget(r) }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.vertical, MB.Space.m)
    }

    private func strip(_ r: StaffingPlan.Row, _ s: StaffingPlanSummary) -> some View {
        let faces: [StaffingPlanSummary.Seat] = s.seats[r.id] ?? []
        let total: Int = max(r.target, faces.count)
        let shown: Int = min(total, Self.seatLimit)
        return HStack(spacing: MB.Space.xs) {
            ForEach(0..<shown, id: \.self) { (n: Int) in
                if n < faces.count {
                    MBPortrait(face: faces[n].face, name: faces[n].name, mood: nil, size: .s, label: faces[n].name, ring: .none)
                        .transition(.opacity)
                } else {
                    DashedPlace(size: .s).transition(.opacity)
                }
            }
            if total > shown { Text("+\(total - shown)").mbText(.micro) }
        }
        .animation(MBMotion.enter, value: shown)
    }

    private func setTarget(_ r: StaffingPlan.Row, _ value: Int) {
        let ok: Bool = store.act { $0.setHeadcountTarget(companyID: companyID, role: r.role, target: value, seasonal: r.seasonal) } ?? false
        if !ok { MBHaptics.play(.refuse); store.show("That post cannot be set here.", tone: "warn") }
    }

    private func resetTarget(_ r: StaffingPlan.Row) {
        let ok: Bool = store.act { $0.resetHeadcountTarget(companyID: companyID, role: r.role, seasonal: r.seasonal) } ?? false
        if ok { store.show("Back to the usual number.", tone: "n") } else { MBHaptics.play(.refuse); store.show("That post cannot be set here.", tone: "warn") }
    }
}
