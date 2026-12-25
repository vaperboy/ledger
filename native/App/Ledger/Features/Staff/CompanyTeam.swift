import SwiftUI
import GameCore
import Countries
import Businesses
import Employees
import Simulation

struct CompanyTeam: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var hiring = false
    @State private var hireRole: String?
    @State private var showPerks = false
    @State private var showLayoff = false
    @State private var showPay = false

    var body: some View {
        let id = company.id
        let summary = store.summary("team.\(id)") { TeamWallSummary.make($0, companyID: id) } ?? nil
        let currency: Currency? = store.memo("team-currency.\(id)") { e in e.state.company(id).map { e.currency(for: $0) } } ?? nil
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if let summary, let currency {
                if summary.headcount == 0 && summary.manager == nil {
                    TeamEmpty(companyID: id, currency: currency, onHire: { (role: String?) in hireRole = role; hiring = true })
                } else {
                    TeamHeadline(summary: summary, currency: currency, onHire: { hireRole = nil; hiring = true })
                }
                TeamThankYous(companyID: id)
                if CompanyManagement.showsRoster(company) {
                    VStack(spacing: 0) {
                        MBHairline()
                        ManagerHomeRow(companyID: id)
                    }
                }
                if summary.headcount > 0 || summary.manager != nil {
                    TeamWall(summary: summary).coachAnchor(.teamWall)
                    if !summary.openRoles.isEmpty {
                        TeamOpenPlaces(roles: summary.openRoles, currency: currency, blocked: summary.hireBlock != nil,
                                       onHire: { (role: String) in hireRole = role; hiring = true })
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: MB.Space.s) { pageButtons }
                    VStack(spacing: MB.Space.s) { pageButtons }
                }
                if summary.canLayOff {
                    Button("Cut the wage bill") { showLayoff = true }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("team-layoff")
                }
            }
        }
        .navigationDestination(isPresented: $showPay) {
            MBScroll(lazy: false) {
                TeamPayPage(companyID: id)
                    .padding(.bottom, MB.Space.xl)
            }
            .mbScreen(title: "Pay and hours", subtitle: company.name)
            .modifier(CompanyColours(companyID: id))
        }
        .navigationDestination(isPresented: $showLayoff) {
            MBScroll(lazy: false) {
                LayoffPage(companyID: id, counts: summary?.layoffCounts ?? [], onClose: { showLayoff = false })
                    .padding(.bottom, MB.Space.xl)
            }
            .mbScreen(title: "Pay less", subtitle: company.name)
            .modifier(CompanyColours(companyID: id))
        }
        .navigationDestination(isPresented: $hiring) {
            HireWorkersView(companyID: id, startRole: hireRole)
        }
        .navigationDestination(isPresented: $showPerks) {
            MBScroll(lazy: false) {
                CompanyPerksPopup(companyID: id, onClose: { showPerks = false })
                    .padding(.bottom, MB.Space.xl)
            }
            .mbScreen(title: "Perks", subtitle: company.name)
            .modifier(CompanyColours(companyID: id))
        }
        .navigationDestination(item: Binding<WorkerPopupRef?>(get: { store.workerPopup }, set: { store.workerPopup = $0 })) { w in
            WorkerProfilePage(worker: w, companyName: company.name)
        }
    }

    @ViewBuilder private var pageButtons: some View {
        Button { showPerks = true } label: { Text("Perks").frame(maxWidth: .infinity) }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .accessibilityIdentifier("team-perks")
        Button { showPay = true } label: { Text("Pay and hours").frame(maxWidth: .infinity) }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .accessibilityIdentifier("team-pay")
    }
}

struct WorkerProfilePage: View {
    var worker: WorkerPopupRef
    var companyName: String
    @State private var step = WorkerProfileSheet.Step.profile

    var body: some View {
        MBScroll(lazy: false) {
            WorkerProfileSheet(companyID: worker.companyID, employeeID: worker.id, step: $step)
                .padding(.bottom, MB.Space.xl)
        }
        .mbScreen(title: step.title ?? worker.name, subtitle: step.title == nil ? companyName : worker.name)
        .mbBack(step == .profile ? nil : { step = .profile })
        .swipeBackEnabled(canStep: { step != .profile }, step: { step = .profile })
        .modifier(CompanyColours(companyID: worker.companyID))
    }
}

struct TeamNeedSummary: ScreenSummary {
    struct Role: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var count: Int
        var pay: Double
    }

    struct Candidate: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var face: String?
        var role: String
        var roleName: String
        var ask: Double
    }

    var roles: [Role]
    var candidates: [Candidate]
    var lost: Int
    var block: String?

    static func openRoles(_ e: GameEngine, companyID: Int, options: [RoleOption]) -> [Role] {
        var open: [(id: String, name: String, count: Int)] = e.staffingPlan(companyID: companyID)
            .filter { (r: StaffingPlan.Row) -> Bool in r.vacancies > 0 && !r.seasonal && r.role != StaffingPlan.managerRole }
            .map { (r: StaffingPlan.Row) -> (id: String, name: String, count: Int) in (r.role, r.roleName, r.vacancies) }
        if open.isEmpty {
            open = options.filter { (o: RoleOption) -> Bool in o.isCore && !o.filled }.map { (o: RoleOption) -> (id: String, name: String, count: Int) in (o.id, o.name, 1) }
        }
        return open.map { (r: (id: String, name: String, count: Int)) -> Role in
            Role(id: r.id, name: r.name, count: r.count, pay: e.goingRate(for: .worker(role: r.id), companyID: companyID))
        }
    }

    static func make(_ e: GameEngine, companyID: Int) -> TeamNeedSummary {
        let options: [RoleOption] = e.recommendedRoles(companyID: companyID)
        let waiting: [Candidate] = e.applicants(companyID: companyID).prefix(3).map { (a: Applicant) -> Candidate in
            Candidate(id: a.personID, name: a.name, face: a.faceKey, role: a.role,
                      roleName: options.first(where: { (o: RoleOption) -> Bool in o.id == a.role })?.name ?? (a.role.prefix(1).uppercased() + a.role.dropFirst()),
                      ask: e.applicantAskPreview(personID: a.personID, companyID: companyID)?.ask ?? a.marketMonthly)
        }
        return TeamNeedSummary(
            roles: openRoles(e, companyID: companyID, options: options),
            candidates: waiting, lost: e.customerHours(companyID: companyID)?.turnedAway ?? 0, block: e.hireBlock(companyID: companyID))
    }
}

private struct TeamEmpty: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var currency: Currency
    var onHire: (String?) -> Void

    var body: some View {
        let id: Int = companyID
        let s: TeamNeedSummary? = store.summary("teamNeed.\(id)") { (e: GameEngine) -> TeamNeedSummary in TeamNeedSummary.make(e, companyID: id) }
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("No staff yet").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(s.map { (n: TeamNeedSummary) -> String in n.lost > 0 ? "\(n.lost.countText("customer")) gave up waiting on the last day." : "Hire people to cover the work." } ?? "Hire people to cover the work.")
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if let s {
                if !s.roles.isEmpty { needed(s.roles) }
                if !s.candidates.isEmpty { applied(s.candidates) }
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Button("Hire") { onHire(nil) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(s?.block != nil)
                    .coachAnchor(.teamHire)
                    .accessibilityIdentifier("team-hire-workers")
                if let block = s?.block { Text(block).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("empty-team")
    }

    private func needed(_ roles: [TeamNeedSummary.Role]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Who you need").mbText(.caption, color: MB.inkSoft)
            MBRowStack(inset: 0) {
                ForEach(roles) { (r: TeamNeedSummary.Role) in
                    Button { MBHaptics.play(.tick); onHire(r.id) } label: {
                        MBRow(title: r.count > 1 ? "\(r.name) \u{00D7} \(r.count)" : r.name, subtitle: "City average a month", chevron: true, trailing: {
                            Text(currency.compact(r.pay)).mbText(.rowFigure)
                        })
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("team-need-\(r.id)")
                }
            }
        }
    }

    private func applied(_ people: [TeamNeedSummary.Candidate]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Waiting to hear from you").mbText(.caption, color: MB.inkSoft)
            MBRowStack(inset: 0) {
                ForEach(people) { (p: TeamNeedSummary.Candidate) in
                    Button { MBHaptics.play(.tick); onHire(p.role) } label: {
                        MBRow(title: p.name, subtitle: "\(p.roleName), asks \(currency.compact(p.ask)) a month", chevron: true, leading: {
                            MBPortrait(face: p.face.map { MBArtKey.face($0) }, name: p.name, mood: nil, size: .m, label: p.name, ring: .none)
                        })
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("team-candidate-\(p.id)")
                }
            }
        }
    }
}

private struct TeamHeadline: View {
    var summary: TeamWallSummary
    var currency: Currency
    var onHire: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(summary.headline).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if !summary.subline.isEmpty {
                        Text(summary.subline).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: MB.Space.s)
                MBRoundButton(icon: .plus, label: "Hire", action: onHire)
                    .disabled(summary.hireBlock != nil)
                    .coachAnchor(.teamHire, enabled: summary.hireBlock == nil)
                    .accessibilityIdentifier("team-hire-workers")
            }
            Text("\(summary.headcount) \(summary.headcount == 1 ? "person" : "people") \u{00B7} \(currency.compact(summary.monthlyCost)) a month")
                .mbText(.caption, color: MB.inkSoft)
                .accessibilityIdentifier("people-cost-card")
            if let block = summary.hireBlock {
                Text(block).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TeamOpenPlaces: View {
    var roles: [TeamNeedSummary.Role]
    var currency: Currency
    var blocked: Bool
    var onHire: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(roles) { (r: TeamNeedSummary.Role) in
                MBHairline()
                HStack(spacing: MB.Space.m) {
                    Circle()
                        .strokeBorder(MB.inkFaint, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                        .frame(width: MBPortrait.Size.m.rawValue, height: MBPortrait.Size.m.rawValue)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(r.count > 1 ? "\(r.name) \u{00D7} \(r.count)" : r.name).mbText(.name)
                        Text("City average \(currency.compact(r.pay))").mbText(.caption, color: MB.inkSoft)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: MB.Space.s)
                    Button("Hire") { onHire(r.id) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .mbFixedUnlessLarge()
                        .disabled(blocked)
                        .accessibilityLabel("Hire \(r.name)")
                        .accessibilityIdentifier("team-need-\(r.id)")
                }
                .padding(.vertical, MB.Space.m)
            }
        }
    }
}

struct TeamPaySummary: ScreenSummary {
    struct Person: Equatable, Sendable, Identifiable {
        let id: Int
        var name: String
        var face: String?
        var roleName: String
        var hours: Double
        var wage: Double
        var cityPay: Double?
        var fairPay: Double?
        var underpaid = false
    }

    var people: [Person]

    static func make(_ e: GameEngine, companyID: Int) -> TeamPaySummary {
        guard let co = e.state.company(companyID) else { return TeamPaySummary(people: []) }
        let people: [Person] = e.state.staff(of: co).map { (m) -> Person in
            let person = e.state.people[m.id]
            let profile = e.workerProfile(companyID: companyID, employeeID: m.id)
            let standing = e.staffProfile(companyID: companyID, staffID: m.id)
            return Person(id: m.id, name: person?.name ?? roleLabel(m.role), face: person?.faceKey, roleName: profile?.roleName ?? roleLabel(m.role),
                          hours: profile?.hoursPerWeek ?? 0, wage: m.monthlyWage, cityPay: e.staffCityPay(companyID: companyID, staffID: m.id),
                          fairPay: standing?.fairPay, underpaid: standing?.underpaid ?? false)
        }
        return TeamPaySummary(people: people.sorted { (a: Person, b: Person) -> Bool in (a.roleName, a.name) < (b.roleName, b.name) })
    }
}

struct TeamPayPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        let id: Int = companyID
        if let e = store.engine, let co = e.state.company(id),
           let team = store.summary("team.\(id)", { TeamWallSummary.make($0, companyID: id) }) ?? nil {
            let currency: Currency = e.currency(for: co)
            let pay: TeamPaySummary = store.summary("teamPay.\(id)") { (held: GameEngine) -> TeamPaySummary in TeamPaySummary.make(held, companyID: id) } ?? TeamPaySummary(people: [])
            VStack(alignment: .leading, spacing: MB.Space.xl) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("\(currency.compact(team.monthlyCost)) a month").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if !team.wagesLine.isEmpty { Text(team.wagesLine).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                    if !team.placesLine.isEmpty { Text(team.placesLine).mbText(.caption, color: MB.inkSoft) }
                }
                if !pay.people.isEmpty {
                    LazyVStack(spacing: 0) {
                        ForEach(pay.people) { (p: TeamPaySummary.Person) in
                            MBHairline()
                            row(p, currency)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Staffing plan").mbText(.cardTitle)
                    StaffingPlanView(companyID: id)
                }
                CompanyLabourCard(engine: e, company: co)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func row(_ p: TeamPaySummary.Person, _ currency: Currency) -> some View {
        let gap: String = p.cityPay.map { WorkerProfileSummary.payGap(p.wage, city: $0) } ?? ""
        let good: String = p.fairPay.map { ": \(currency.compact($0)) a month" } ?? ""
        return HStack(spacing: MB.Space.m) {
            MBPortrait(face: p.face.map { MBArtKey.face($0) }, name: p.name, mood: nil, size: .m, label: p.name, ring: .none)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(p.name).mbText(.name)
                Text("\(p.roleName), \(HireWords.hours(p.hours))").mbText(.caption, color: MB.inkSoft)
                if !gap.isEmpty { Text(gap).mbText(.caption, color: p.underpaid ? MB.caution : MB.inkSoft) }
                if p.underpaid {
                    Text(WorkerProfileSummary.cap(StaffProfile.underpaidReason) + good).mbText(.caption, color: MB.caution)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: MB.Space.s)
            MBMoney(amount: p.wage, currency: currency, role: .rowFigure, kind: .cost)
        }
        .padding(.vertical, MB.Space.m)
        .accessibilityElement(children: .combine)
    }
}
