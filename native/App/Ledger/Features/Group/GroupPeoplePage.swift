import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct GroupCrewSummary: ScreenSummary {
    struct Crew: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var staff: Int
        var empty: Int
        var runner: String
        var runnerName: String
        var face: String?
        var isOwner: Bool = false
    }

    struct Member: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var title: String
        var wage: String?
        var face: String?
    }

    var crews: [Crew]
    var staff: Int
    var wages: String
    var office: [Member]

    var emptyPlaces: Int { crews.reduce(0) { $0 + $1.empty } }

    @MainActor static func make(_ e: GameEngine, team: TeamOverview? = nil) -> GroupCrewSummary {
        let ov: TeamOverview = team ?? e.teamOverview()
        let cur: Currency = e.homeCurrency
        var open: [Int: Int] = [:]
        for v in ov.vacancies { if let id = v.companyID { open[id, default: 0] += 1 } }
        var issues: [Int: Int] = [:]
        for i in ov.issues where i.beyondAuthority { if let id = i.companyID { issues[id, default: 0] += 1 } }
        var faces: [Int: String] = [:]
        var byName: [String: String] = [:]
        for (id, p) in e.state.people {
            faces[id] = p.faceKey
            if byName[p.name] == nil { byName[p.name] = p.faceKey }
        }
        let owner: String = ProfileLocal.shared.shown(e.state.player.name)
        let crews: [Crew] = ov.companies.map { (l: TeamOverview.CompanyLine) -> Crew in
            let managerID: Int? = e.state.company(l.id)?.managerID
            let name: String = l.managerTitle == nil ? owner : l.managedBy
            var parts: [String] = [name, l.managerTitle ?? (l.staff == 0 ? "You run it alone" : "You run it")]
            if let n = issues[l.id], n > 0 {
                parts.append("\(n) passed up to you")
            } else if l.managerTitle != nil {
                switch l.authority {
                case 0: parts.append("Asks you first")
                case 1: parts.append("Within your limits")
                case 2: parts.append("Full control")
                default: break
                }
            }
            let face: String? = managerID.flatMap { (i: Int) -> String? in faces[i] } ?? (l.managerTitle != nil ? byName[l.managedBy] : nil)
            return Crew(id: l.id, name: l.name, staff: l.staff, empty: open[l.id] ?? 0, runner: parts.joined(separator: " \u{00B7} "), runnerName: name, face: face, isOwner: l.managerTitle == nil)
        }
        let office: [Member] = ov.members.filter { (m: TeamOverview.Member) -> Bool in m.companyID == nil }
            .map { (m: TeamOverview.Member) -> Member in
                Member(id: "group-staff-\(m.id)", name: m.name, title: m.role, wage: m.monthlyWage > 0 ? cur.compact(m.monthlyWage) : nil,
                       face: m.personID.flatMap { (i: Int) -> String? in faces[i] })
            }
        let wages: Double = ov.companies.reduce(0) { (a: Double, l: TeamOverview.CompanyLine) -> Double in a + l.monthlyWages }
            + ov.members.reduce(0) { (a: Double, m: TeamOverview.Member) -> Double in a + m.monthlyWage }
        return GroupCrewSummary(crews: crews, staff: crews.reduce(0) { $0 + $1.staff }, wages: cur.compact(wages), office: office)
    }
}

struct GroupPeoplePage: View {
    @Environment(GameStore.self) var store
    var body: some View {
        let sum: GroupCrewSummary? = store.summary("groupCrew") { (e: GameEngine) -> GroupCrewSummary in GroupCrewSummary.make(e, team: store.teamOverviewNow) }
        LookPage(title: "People") {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let sum {
                    total(sum)
                    ForEach(sum.crews) { (c: GroupCrewSummary.Crew) in CrewRow(crew: c) }
                    if sum.emptyPlaces > 0 {
                        Text("\(sum.emptyPlaces) \(sum.emptyPlaces == 1 ? "place is" : "places are") empty").mbText(.caption, color: MB.inkSoft)
                    }
                    if !sum.office.isEmpty { office(sum.office) }
                }
            }
        }
    }

    private func office(_ members: [GroupCrewSummary.Member]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Group office").mbText(.cardTitle, color: MB.ink)
            ForEach(members) { (m: GroupCrewSummary.Member) in
                MBRow(title: m.name, subtitle: m.title,
                      leading: { MBPortrait(face: m.face.map { (k: String) -> MBArtKey in .face(k) }, name: m.name, mood: nil, size: .s, label: m.name, ring: .none) },
                      trailing: { if let w = m.wage { Text(w).mbText(.rowFigure, color: MB.ink) } })
                    .accessibilityIdentifier(m.id)
            }
        }
    }

    private func total(_ sum: GroupCrewSummary) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: MB.Space.m) {
            Text("\(sum.staff)").mbText(.dashFigure, color: MB.ink)
            Text("work for you\n\(sum.wages) in wages a month").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct CrewRow: View {
    let crew: GroupCrewSummary.Crew
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let head: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            head {
                Text(crew.name).mbText(.name, color: MB.ink).lineLimit(type.isAccessibilitySize ? 4 : 2)
                if !type.isAccessibilitySize { Spacer(minLength: MB.Space.s) }
                Text(crew.empty > 0 ? "\(crew.staff) of \(crew.staff + crew.empty)" : "\(crew.staff)").mbText(.rowFigure, color: MB.ink)
                if crew.empty > 0 {
                    Button("Hire") { MBHaptics.play(.tick); store.openHire(companyID: crew.id) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("group-crew-hire-\(crew.id)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: MB.Space.s) {
                if crew.isOwner {
                    MBPortrait(look: ProfileLocal.shared.avatar, mood: nil, size: .xs, label: crew.runnerName, ring: .none)
                } else {
                    MBPortrait(face: crew.face.map { (k: String) -> MBArtKey in .face(k) }, name: crew.runnerName, mood: nil, size: .xs, label: crew.runnerName, ring: .none)
                }
                Text(crew.runner).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("group-who-\(crew.id)")
            PeopleDots(staff: crew.staff, empty: crew.empty)
        }
        .padding(.bottom, MB.Space.s)
        .overlay(alignment: .bottom) { MBHairline() }
    }
}

struct PeopleDots: View {
    let staff: Int
    let empty: Int

    private static let limit = 40

    private var shownStaff: Int { min(staff, Self.limit) }
    private var shownEmpty: Int { min(empty, 8) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 12, maximum: 12), spacing: MB.Space.xs)], alignment: .leading, spacing: MB.Space.xs) {
                ForEach(0..<(shownStaff + shownEmpty), id: \.self) { (n: Int) in
                    if n < shownStaff {
                        Circle().fill(MBPageInk(MB.ink).opacity(0.8)).frame(width: 12, height: 12)
                    } else {
                        Circle().strokeBorder(MBPageInk(MB.brass), lineWidth: 2).frame(width: 12, height: 12)
                    }
                }
            }
            .accessibilityHidden(true)
            if staff > Self.limit {
                Text("and \(staff - Self.limit) more people").mbText(.micro, color: MB.inkSoft)
            }
        }
    }
}
