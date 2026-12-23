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
    }

    var crews: [Crew]
    var staff: Int
    var wages: String

    var emptyPlaces: Int { crews.reduce(0) { $0 + $1.empty } }

    static func make(_ e: GameEngine) -> GroupCrewSummary {
        let ov: TeamOverview = e.teamOverview()
        var open: [Int: Int] = [:]
        for v in ov.vacancies { if let id = v.companyID { open[id, default: 0] += 1 } }
        let crews: [Crew] = ov.companies.map { (l: TeamOverview.CompanyLine) -> Crew in Crew(id: l.id, name: l.name, staff: l.staff, empty: open[l.id] ?? 0) }
        let wages: Double = ov.companies.reduce(0) { (a: Double, l: TeamOverview.CompanyLine) -> Double in a + l.monthlyWages }
            + ov.members.reduce(0) { (a: Double, m: TeamOverview.Member) -> Double in a + m.monthlyWage }
        return GroupCrewSummary(crews: crews, staff: crews.reduce(0) { $0 + $1.staff }, wages: e.homeCurrency.compact(wages))
    }
}

struct GroupPeoplePage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine

    var body: some View {
        let sum: GroupCrewSummary? = store.summary("groupCrew") { (e: GameEngine) -> GroupCrewSummary in GroupCrewSummary.make(e) }
        LookPage(title: "People") {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let sum {
                    total(sum)
                    ForEach(sum.crews) { (c: GroupCrewSummary.Crew) in CrewRow(crew: c) }
                    if sum.emptyPlaces > 0 {
                        Text("\(sum.emptyPlaces) \(sum.emptyPlaces == 1 ? "place is" : "places are") empty").mbText(.caption, color: MB.inkSoft)
                    }
                }
                GroupPeopleTab(engine: engine)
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

    private static let limit = 40

    private var shownStaff: Int { min(crew.staff, Self.limit) }
    private var shownEmpty: Int { min(crew.empty, 8) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                Text(crew.name).mbText(.name, color: MB.ink).lineLimit(2)
                Spacer(minLength: MB.Space.s)
                Text(crew.empty > 0 ? "\(crew.staff) of \(crew.staff + crew.empty)" : "\(crew.staff)").mbText(.rowFigure, color: MB.ink)
                if crew.empty > 0 {
                    Button("Hire") { MBHaptics.play(.tick); store.openHire(companyID: crew.id) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("group-crew-hire-\(crew.id)")
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 12, maximum: 12), spacing: MB.Space.xs)], alignment: .leading, spacing: MB.Space.xs) {
                ForEach(0..<(shownStaff + shownEmpty), id: \.self) { (n: Int) in
                    if n < shownStaff {
                        Circle().fill(MB.ink.opacity(0.8)).frame(width: 12, height: 12)
                    } else {
                        Circle().strokeBorder(MB.brass, lineWidth: 2).frame(width: 12, height: 12)
                    }
                }
            }
            .accessibilityHidden(true)
            if crew.staff > Self.limit {
                Text("and \(crew.staff - Self.limit) more people").mbText(.micro, color: MB.inkSoft)
            }
        }
        .padding(.bottom, MB.Space.s)
        .overlay(alignment: .bottom) { MBHairline() }
    }
}
