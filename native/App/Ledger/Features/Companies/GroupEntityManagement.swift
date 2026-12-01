import SwiftUI
import GameCore
import Businesses
import Simulation

struct GroupEntityManagement: View {
    @EnvironmentObject var store: GameStore
    var engine: GameEngine
    var entity: GroupEntity
    @State private var picked: Int?

    private var liveMembers: [Company] {
        entity.members.compactMap { (id: Int) -> Company? in engine.state.company(id) }.filter { (c: Company) -> Bool in c.status.isLive }
    }

    var body: some View {
        let members: [Company] = liveMembers
        let chosen: Int = picked ?? entity.companyID
        let co: Company? = members.first { (c: Company) -> Bool in c.id == chosen } ?? engine.state.company(entity.companyID)
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            if members.count > 1 { picker(members, selected: co?.id ?? chosen) }
            if let co {
                people(co)
            } else {
                Text("This company no longer exists.").textStyle(.body, tint: Theme.inkFaint)
            }
        }
    }

    private func picker(_ members: [Company], selected: Int) -> some View {
        WrapRow(spacing: Theme.Space.s) {
            ForEach(members) { (c: Company) in
                pickChip(c, on: c.id == selected)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pickChip(_ c: Company, on: Bool) -> some View {
        let id: Int = c.id
        return Button { MBHaptics.play(.select); picked = id } label: {
            Text(c.name).textStyle(.body, tint: on ? Theme.ink : Theme.inkFaint, weight: on ? .semibold : .regular)
                .lineLimit(1)
                .padding(.horizontal, Theme.Space.m).frame(minHeight: 44)
                .background(Capsule().fill(on ? Theme.accentWash : Theme.surface))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
    }

    private func delegationSentence(_ line: DelegationLine, _ co: Company) -> String {
        let runner: String? = engine.groupManagement().lines.first(where: { (l: GroupManagement.Line) -> Bool in l.id == co.id })?.runner?.name
        func who(_ role: String) -> String {
            switch role {
            case "Manager": return runner ?? "the manager"
            case "You", "You (a reminder)": return "you"
            case "Staff": return "the staff"
            default: return "the " + role.lowercased()
            }
        }
        return "Complaints go to \(who(line.complaints)). Hiring is approved by \(who(line.rehire))."
    }

    @ViewBuilder private func people(_ co: Company) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text("PEOPLE").capsLabel()
            if let line = engine.delegationLines().first(where: { (d: DelegationLine) -> Bool in d.id == co.id }) {
                Text(delegationSentence(line, co))
                    .textStyle(.caption, tint: Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("management-delegation")
            }
            CompanyManagement(engine: engine, company: co, showAll: true)
            CompanyTeamRoster(engine: engine, company: co)
            hireRow(co)
            openPosts(co)
        }
    }

    private func hireRow(_ co: Company) -> some View {
        let n: Int = engine.applicants(companyID: co.id).count
        return LedgerRow(leading: .glyph(Glyph.hire), title: "Hire", subtitle: "Pick a role, see applicants, make an offer",
                         value: n == 0 ? "" : "\(n) waiting", identifier: "group-hire") {
            store.openHire(companyID: co.id)
        }
    }

    @ViewBuilder private func openPosts(_ co: Company) -> some View {
        let all: [TeamOverview.Vacancy] = (store.teamOverviewNow ?? engine.teamOverview()).vacancies
        let mine: [TeamOverview.Vacancy] = all.filter { (v: TeamOverview.Vacancy) -> Bool in
            v.companyID == co.id || (entity.chainID != nil && v.chainID == entity.chainID)
        }
        if !mine.isEmpty {
            Card(padding: Theme.Space.xs, radius: Theme.Radius.hero) {
                VStack(spacing: 0) {
                    ForEach(Array(mine.enumerated()), id: \.element.id) { (n: Int, v: TeamOverview.Vacancy) in
                        OpenPostRow(engine: engine, vacancy: v, first: n == 0)
                    }
                }
            }
        }
    }
}
