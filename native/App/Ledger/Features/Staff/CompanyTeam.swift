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

    var body: some View {
        let id = company.id
        let summary = store.summary("team.\(id)") { TeamWallSummary.make($0, companyID: id) } ?? nil
        let currency: Currency? = store.memo("team-currency.\(id)") { e in e.state.company(id).map { e.currency(for: $0) } } ?? nil
        VStack(spacing: MB.Space.gutter) {
            if let summary, let currency {
                if summary.headcount == 0 && summary.manager == nil {
                    TeamEmpty(companyID: id, currency: currency, onHire: { (role: String?) in hireRole = role; hiring = true })
                } else {
                    TeamHeadline(summary: summary, currency: currency, onHire: { hireRole = nil; hiring = true })
                }
                if CompanyManagement.showsRoster(company) { ManagerHomeRow(companyID: id).mbCard(lift: .flat) }
                if summary.headcount > 0 || summary.manager != nil {
                    TeamWall(summary: summary).coachAnchor(.teamWall)
                }
                Button { showPerks = true } label: {
                    MBRow(title: "Perks", subtitle: "Cars and benefits for every worker", chevron: true, leading: {
                        MBIconView(.gift, size: MB.Icon.m, color: MB.brass).mbSlotWell(radius: 18)
                    }, trailing: {
                        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                            Text(summary.perksOn == 0 ? "None" : "\(summary.perksOn) on").mbText(.caption)
                            if summary.perksOn > 0 { MBMoney(amount: summary.perksMonthly, currency: currency, role: .smallFigure, kind: .cost) }
                        }
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("team-perks")
                .mbCard(lift: .flat)
                if summary.canLayOff {
                    Button { showLayoff = true } label: {
                        MBRow(title: "Lay off the weakest", subtitle: "Cuts the wage bill; severance is paid now", chevron: true, leading: {
                            MBIconView(.personMinus, size: MB.Icon.m, color: MB.loss).mbSlotWell(radius: 18)
                        })
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("team-layoff")
                    .mbCard(lift: .flat)
                }
            }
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
        .mbSheet(isPresented: $showLayoff, title: "Lay off", detent: .fit) {
            LayoffSheet(companyID: id, counts: summary?.layoffCounts ?? [], onClose: { showLayoff = false })
        }
        .navigationDestination(item: Binding<WorkerPopupRef?>(get: { store.workerPopup }, set: { store.workerPopup = $0 })) { w in
            MBScroll(lazy: false) {
                WorkerProfileSheet(companyID: w.companyID, employeeID: w.id)
                    .padding(.bottom, MB.Space.xl)
            }
            .mbScreen(title: w.name, subtitle: company.name)
            .modifier(CompanyColours(companyID: w.companyID))
        }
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

    static func make(_ e: GameEngine, companyID: Int) -> TeamNeedSummary {
        let options: [RoleOption] = e.recommendedRoles(companyID: companyID)
        var open: [(id: String, name: String, count: Int)] = e.staffingPlan(companyID: companyID)
            .filter { (r: StaffingPlan.Row) -> Bool in r.vacancies > 0 && !r.seasonal && r.role != StaffingPlan.managerRole }
            .map { (r: StaffingPlan.Row) -> (id: String, name: String, count: Int) in (r.role, r.roleName, r.vacancies) }
        if open.isEmpty {
            open = options.filter { (o: RoleOption) -> Bool in o.isCore && !o.filled }.map { (o: RoleOption) -> (id: String, name: String, count: Int) in (o.id, o.name, 1) }
        }
        let waiting: [Candidate] = e.applicants(companyID: companyID).prefix(3).map { (a: Applicant) -> Candidate in
            Candidate(id: a.personID, name: a.name, face: a.faceKey, role: a.role,
                      roleName: options.first(where: { (o: RoleOption) -> Bool in o.id == a.role })?.name ?? (a.role.prefix(1).uppercased() + a.role.dropFirst()),
                      ask: e.applicantAskPreview(personID: a.personID, companyID: companyID)?.ask ?? a.marketMonthly)
        }
        return TeamNeedSummary(
            roles: open.map { (r: (id: String, name: String, count: Int)) -> Role in
                Role(id: r.id, name: r.name, count: r.count, pay: e.goingRate(for: .worker(role: r.id), companyID: companyID))
            },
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
                Text("Nobody works here yet").mbText(.screenTitle).fixedSize(horizontal: false, vertical: true)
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
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.l) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("\(summary.headcount)").mbText(.bigFigure).contentTransition(.numericText(value: Double(summary.headcount)))
                    Text(summary.headcount == 1 ? "person" : "people").mbText(.caption)
                }
                Rectangle().fill(MB.hair).frame(width: 1, height: 40)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    MBRollingFigure(value: summary.monthlyCost, currency: currency, role: .bigFigure, kind: .cost, feedback: false)
                    Text("a month").mbText(.caption)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(summary.headcount) \(summary.headcount == 1 ? "person" : "people"), \(Int(summary.monthlyCost.rounded())) a month")
            .accessibilityIdentifier("people-cost-card")
            if !summary.wagesLine.isEmpty { Text(summary.wagesLine).mbText(.caption) }
            Button("Hire", action: onHire)
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(summary.hireBlock != nil)
                .coachAnchor(.teamHire, enabled: summary.hireBlock == nil)
                .accessibilityIdentifier("team-hire-workers")
            if let block = summary.hireBlock {
                Text(block).mbText(.caption, color: MB.caution)
            } else if !summary.placesLine.isEmpty {
                Text(summary.placesLine).mbText(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
