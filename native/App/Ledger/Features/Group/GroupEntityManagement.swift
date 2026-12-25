import SwiftUI
import GameCore
import Businesses
import Simulation

struct GroupEntityManagement: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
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
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            if members.count > 1 { picker(members, selected: co?.id ?? chosen) }
            if let co {
                people(co)
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-companyGone")
            }
        }
    }

    private func picker(_ members: [Company], selected: Int) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                ForEach(members) { (c: Company) in
                    let id: Int = c.id
                    MBChip(title: c.name, isSelected: id == selected) {
                        MBHaptics.play(.select)
                        withAnimation(MBMotion.pill) { picked = id }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private func people(_ co: Company) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("People").mbText(.cardTitle, color: MB.inkBright)
            crewDots(co)
            if let sentence = store.summary("groupMgmt", { (e: GameEngine) -> GroupDelegationSummary in GroupDelegationSummary.make(e) })?.sentences[co.id] {
                Text(sentence)
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("management-delegation")
            }
            CompanyManagement(engine: engine, company: co, showAll: true)
            hireRow(co)
            openPosts(co)
        }
    }

    @ViewBuilder private func crewDots(_ co: Company) -> some View {
        let sum: GroupCrewSummary? = store.summary("groupCrew") { (e: GameEngine) -> GroupCrewSummary in GroupCrewSummary.make(e, team: store.teamOverviewNow) }
        if let crew = sum?.crews.first(where: { (c: GroupCrewSummary.Crew) -> Bool in c.id == co.id }) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(crew.empty > 0 ? "\(crew.staff) of \(crew.staff + crew.empty) places filled" : "\(crew.staff) on the team")
                    .mbText(.caption, color: MB.inkSoft)
                PeopleFaces(people: crew.people, staff: crew.staff, empty: crew.empty)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("management-people")
        }
    }

    private func hireRow(_ co: Company) -> some View {
        let n: Int = engine.applicants(companyID: co.id).count
        return Button { MBHaptics.play(.tick); store.openHire(companyID: co.id) } label: {
            MBRow(title: "Hire", subtitle: "Pick a role, see applicants, make an offer", chevron: true,
                  leading: { MBIconView(.personPlus, size: 20, color: MB.brass) },
                  trailing: { if n > 0 { Text("\(n) waiting").mbText(.caption, color: MB.inkSoft) } })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("group-hire")
    }

    @ViewBuilder private func openPosts(_ co: Company) -> some View {
        let all: [TeamOverview.Vacancy] = (store.teamOverviewNow ?? engine.teamOverview()).vacancies
        let mine: [TeamOverview.Vacancy] = all.filter { (v: TeamOverview.Vacancy) -> Bool in
            v.companyID == co.id
        }
        if !mine.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(mine.enumerated()), id: \.element.id) { (n: Int, v: TeamOverview.Vacancy) in
                    OpenPostRow(engine: engine, vacancy: v, first: n == 0)
                }
            }
            .mbCard(radius: MB.Radius.stage)
        }
    }
}

struct GroupDelegationSummary: ScreenSummary {
    var sentences: [Int: String]

    static func make(_ e: GameEngine) -> GroupDelegationSummary {
        var out: [Int: String] = [:]
        for d in e.delegationLines() {
            let runner: String? = e.state.company(d.id)?.managerID.flatMap { (id: Int) -> String? in e.state.people[id]?.name }
            func who(_ role: String) -> String {
                switch role {
                case "Manager": return runner ?? "the manager"
                case "You", "You (a reminder)": return "you"
                case "Staff": return "the staff"
                default: return "the " + role.lowercased()
                }
            }
            out[d.id] = "Complaints go to \(who(d.complaints)). Hiring is approved by \(who(d.rehire))."
        }
        return GroupDelegationSummary(sentences: out)
    }
}
