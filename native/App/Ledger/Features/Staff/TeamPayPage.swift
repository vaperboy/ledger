import SwiftUI
import GameCore
import Countries
import Businesses
import Employees
import Simulation

struct TeamPaySummary: ScreenSummary {
    struct Person: Equatable, Sendable, Identifiable {
        let id: Int
        var isManager: Bool
        var name: String
        var face: String?
        var roleName: String
        var hours: Double
        var wage: Double
        var percent: Int?

        var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
    }

    var people: [Person]
    var cost: TeamCost?
    var raise: Person?
    var city: String = ""
    var deskKind: String = ""
    var deskCapacity = 0
    var deskFree = 0
    var deskNames: [String] = []
    var hasPlan = false
    var emptyPlaces = 0
    var country: String = ""
    var flag: String = ""

    static func make(_ e: GameEngine, companyID: Int) -> TeamPaySummary {
        guard let co = e.state.company(companyID) else { return TeamPaySummary(people: []) }
        let lines: [PayLine] = e.payLines(companyID: companyID)
        let people: [Person] = lines.map { (line: PayLine) -> Person in
            let person = e.state.people[line.id]
            let roleName: String = line.isManager ? "Manager" : e.workerProfile(companyID: companyID, employeeID: line.id)?.roleName ?? roleLabel(line.role)
            return Person(id: line.id, isManager: line.isManager, name: person?.name ?? roleName, face: person?.faceKey, roleName: roleName,
                          hours: line.hours, wage: line.pay, percent: line.percentFromCity)
        }
        .sorted { (a: Person, b: Person) -> Bool in
            a.isManager != b.isManager ? a.isManager : (a.roleName, a.name) < (b.roleName, b.name)
        }
        let lowest: Int? = PayLine.furthestBelow(lines)?.id
        let desks: DeskUse? = e.deskUse(companyID: companyID)
        var names: [String] = (desks?.personIDs ?? []).map { id in
            (e.state.people[id]?.name ?? "Someone").split(separator: " ").first.map(String.init) ?? "Someone"
        }
        if desks?.youSit == true { names.insert("You", at: 0) }
        let country = e.currency(for: co).country
        return TeamPaySummary(people: people, cost: e.teamCost(companyID: companyID), raise: people.first { $0.id == lowest },
                              city: CompanyIdentity.make(e, co, ownerName: "").city, deskKind: desks?.kind ?? "", deskCapacity: desks?.capacity ?? 0,
                              deskFree: desks?.free ?? 0, deskNames: names, hasPlan: !e.staffingPlan(companyID: companyID).isEmpty,
                              emptyPlaces: e.teamOpenings(companyID: companyID).filter { !$0.suggested }.reduce(0) { $0 + $1.count },
                              country: country.name, flag: country.flag)
    }
}

struct TeamPayScreen: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        MBScroll(lazy: false) {
            TeamPayPage(companyID: companyID)
                .padding(.bottom, MB.Space.xl)
        }
        .mbScreen(title: "Pay and hours", subtitle: store.engine?.state.company(companyID)?.name ?? "")
        .modifier(CompanyColours(companyID: companyID))
    }
}

struct TeamPayPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbAccent) private var accent
    var companyID: Int
    @State private var showPlan = false
    @State private var showRules = false
    @State private var hiring = false
    @State private var showManager = false
    @State private var worker: WorkerPopupRef?
    @State private var raising: WorkerPopupRef?

    var body: some View {
        let id: Int = companyID
        if let e = store.engine, let co = e.state.company(id),
           let s = store.summary("teamPay.\(id)", { (held: GameEngine) -> TeamPaySummary in TeamPaySummary.make(held, companyID: id) }) {
            let currency: Currency = e.currency(for: co)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if s.people.isEmpty {
                    PeopleHeadline(title: "Nobody to pay yet", line: "Hire people. Their pay and hours show here.")
                    PeopleWideButton(title: "Hire people", id: "team-pay-hire") { hiring = true }
                } else if let cost = s.cost {
                    total(cost, currency)
                    if s.deskCapacity > 0 { desks(s) }
                    if let person = s.raise { strip(person, city: s.city) }
                    VStack(spacing: 0) {
                        ForEach(s.people) { (p: TeamPaySummary.Person) in
                            MBHairline()
                            row(p, currency)
                        }
                    }
                }
                links(s)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .navigationDestination(isPresented: $showPlan) {
                MBScroll(lazy: false) {
                    StaffingPlanView(companyID: id, opensManager: true)
                        .padding(.bottom, MB.Space.xl)
                }
                .mbScreen(title: "Staffing plan", subtitle: co.name)
                .modifier(CompanyColours(companyID: id))
            }
            .navigationDestination(isPresented: $showRules) {
                MBScroll(lazy: false) {
                    PayRulesPage(companyID: id)
                        .padding(.bottom, MB.Space.xl)
                }
                .mbScreen(title: "Pay rules", subtitle: s.country)
                .modifier(CompanyColours(companyID: id))
            }
            .navigationDestination(isPresented: $hiring) {
                HireWorkersView(companyID: id, startRole: nil)
            }
            .navigationDestination(isPresented: $showManager) {
                ManagerPage(companyID: id)
            }
            .navigationDestination(item: $worker) { (w: WorkerPopupRef) in
                WorkerProfilePage(worker: w, companyName: co.name)
            }
            .navigationDestination(item: $raising) { (w: WorkerPopupRef) in
                ContractDiscussionHost(companyID: id, personID: w.id, startTopic: .payRise)
                    .modifier(CompanyColours(companyID: id))
                    .environment(store)
            }
        }
    }

    private func total(_ cost: TeamCost, _ currency: Currency) -> some View {
        let extras: Bool = cost.other >= 1
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            PeopleHeadline(title: "The team costs \(currency.amount(cost.total))",
                           line: extras ? "Each month, with tax, insurance and extras." : "Each month, with tax and insurance.")
            PeopleFigures(figures: [
                PeopleFigure(id: "team-pay-wages", value: currency.amount(cost.pay), caption: "pay to\nthe team"),
                PeopleFigure(id: "team-pay-tax", value: currency.amount(cost.overhead), caption: extras ? "tax, insurance\nand extras" : "tax and\ninsurance"),
                PeopleFigure(id: "team-pay-hours", value: HireWords.hoursNumber(cost.hours) + " h", caption: "of work\na week")
            ])
        }
    }

    private func desks(_ s: TeamPaySummary) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            MBRow(title: s.deskKind == "home" ? "Free places at home" : "Free desks in the office", subtitle: TeamWords.deskUsers(s.deskNames), trailing: {
                Text("\(s.deskFree) of \(s.deskCapacity)").mbText(.rowFigure)
            })
            .accessibilityIdentifier("team-desks")
        }
    }

    private func strip(_ p: TeamPaySummary.Person, city: String) -> some View {
        HStack(spacing: MB.Space.m) {
            MBPortrait(face: p.face.map { MBArtKey.face($0) }, name: p.name, mood: nil, size: .m, label: p.name, ring: .none)
            Text(TeamWords.raise(first: p.firstName, role: p.roleName, city: city)).mbText(.name, color: accent.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            Button {
                MBHaptics.play(.tick)
                raising = WorkerPopupRef(id: p.id, companyID: companyID, name: p.name)
            } label: {
                Text("Raise").mbText(.button, color: accent.color)
                    .padding(.horizontal, MB.Space.l)
                    .frame(minHeight: MB.Space.touch)
                    .background(Capsule().fill(accent.ink))
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Raise \(p.firstName)")
            .accessibilityIdentifier("team-raise")
        }
        .padding(MB.Space.m)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(accent.color))
    }

    private func row(_ p: TeamPaySummary.Person, _ currency: Currency) -> some View {
        Button {
            MBHaptics.play(.tick)
            if p.isManager { showManager = true } else { worker = WorkerPopupRef(id: p.id, companyID: companyID, name: p.name) }
        } label: {
            HStack(spacing: MB.Space.m) {
                MBPortrait(face: p.face.map { MBArtKey.face($0) }, name: p.name, mood: nil, size: .m, label: p.name, ring: .none)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(p.name).mbText(.name)
                    Text("\(p.roleName), \(HireWords.hoursNumber(p.hours)) h a week").mbText(.caption, color: MB.inkSoft)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(currency.amount(p.wage)).mbText(.rowFigure).lineLimit(1).minimumScaleFactor(0.7)
                    if let percent = p.percent {
                        Text(TeamWords.cityGap(percent)).mbText(.caption, color: percent < 0 ? MB.caution : MB.inkSoft)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            .padding(.vertical, MB.Space.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("team-pay-\(p.id)")
    }

    private func links(_ s: TeamPaySummary) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            if s.hasPlan {
                PeopleLink(icon: .team, title: "Staffing plan", value: TeamWords.emptyPlaces(s.emptyPlaces), id: "team-staffing") { showPlan = true }
                MBHairline()
            }
            PeopleLink(icon: .document, title: "Pay rules", value: "\(s.flag) \(s.country)", id: "team-rules") { showRules = true }
            MBHairline()
        }
    }
}
