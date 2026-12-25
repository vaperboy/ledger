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
        var people: [Face] = []
    }

    struct Face: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var face: String?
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
    var inAll: String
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
            let people: [Face] = e.state.staff(ofBusiness: l.id).prefix(PeopleFaces.slots).map { (m: StaffMember) -> Face in
                let person: Person? = e.state.people[m.id]
                return Face(id: m.id, name: person?.name ?? "", face: person?.faceKey)
            }
            return Crew(id: l.id, name: l.name, staff: l.staff, empty: open[l.id] ?? 0, runner: parts.joined(separator: " \u{00B7} "), runnerName: name, face: face, isOwner: l.managerTitle == nil, people: people)
        }
        let office: [Member] = ov.members.filter { (m: TeamOverview.Member) -> Bool in m.companyID == nil }
            .map { (m: TeamOverview.Member) -> Member in
                Member(id: "group-staff-\(m.id)", name: m.name, title: m.role, wage: m.monthlyWage > 0 ? cur.compact(m.monthlyWage) : nil,
                       face: m.personID.flatMap { (i: Int) -> String? in faces[i] })
            }
        let figures: PayFigures = e.payFigures(ov)
        return GroupCrewSummary(crews: crews, staff: crews.reduce(0) { $0 + $1.staff }, wages: cur.compact(figures.pay), inAll: cur.compact(figures.withEmployerCosts), office: office)
    }
}

enum PayWords {
    static func group(pay: String, inAll: String) -> String { "Pay \(pay) a month, \(inAll) with employer costs" }
    static func team(_ headcount: Int, inAll: String) -> String {
        "\(headcount.whole) \(headcount == 1 ? "person" : "people") \u{00B7} \(inAll) a month with employer costs"
    }
}

struct GroupPeoplePage: View {
    @Environment(GameStore.self) var store
    var body: some View {
        let sum: GroupCrewSummary? = store.summary("groupCrew") { (e: GameEngine) -> GroupCrewSummary in GroupCrewSummary.make(e, team: store.teamOverviewNow) }
        LookPage(title: "People", detail: store.engine?.groupName ?? "") {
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
        VStack(alignment: .leading, spacing: 0) {
            Text("\(sum.staff.whole)").mbText(.pageFigure, color: MB.ink)
            Text(sum.staff == 1 ? "person works for you" : "people work for you").mbText(.body, color: MB.inkSoft)
            Text(PayWords.group(pay: sum.wages, inAll: sum.inAll)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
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
            }
            HStack(spacing: MB.Space.s) {
                PeopleFaces(people: crew.people, staff: crew.staff, empty: crew.empty)
                Spacer(minLength: 0)
                if crew.empty > 0 {
                    Button("Hire") { MBHaptics.play(.tick); store.openHire(companyID: crew.id) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .small))
                        .mbFixedUnlessLarge()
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
        }
        .padding(.bottom, MB.Space.s)
        .overlay(alignment: .bottom) { MBHairline() }
    }
}

struct PeopleFaces: View {
    let people: [GroupCrewSummary.Face]
    let staff: Int
    let empty: Int

    static let slots = 6
    private static let placeSize: CGFloat = 38

    static func shown(people: Int, staff: Int, empty: Int) -> (faces: Int, places: Int, more: Int) {
        let places: Int = min(max(0, empty), 2)
        let faces: Int = min(people, places == 0 ? slots : slots - 3)
        return (faces: faces, places: places, more: max(0, staff - faces))
    }

    var body: some View {
        let shown = Self.shown(people: people.count, staff: staff, empty: empty)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.s) {
                if shown.faces > 0 {
                    HStack(spacing: -MB.Space.stageSide) {
                        ForEach(people.prefix(shown.faces)) { (f: GroupCrewSummary.Face) in
                            MBPortrait(face: f.face.map { (k: String) -> MBArtKey in .face(k) }, name: f.name, mood: nil, size: .m, label: f.name, ring: .none)
                        }
                    }
                }
                ForEach(0..<shown.places, id: \.self) { (_: Int) in
                    Circle()
                        .strokeBorder(MBPageInk(MB.brass), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .frame(width: Self.placeSize, height: Self.placeSize)
                }
            }
            if shown.more > 0 {
                Text("and \(shown.more) more people").mbText(.micro, color: MB.inkSoft)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(empty > 0 ? "\(staff) people, \(empty) places empty" : "\(staff) people")
    }
}
