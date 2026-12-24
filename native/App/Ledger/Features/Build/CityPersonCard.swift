import SwiftUI
import GameCore
import Property
import Simulation

struct CityPersonSummary: ScreenSummary {
    var day: PeopleDay?
}

extension GameStore {
    func cityPersonDay(_ personID: String) -> PeopleDay? {
        let held: CityPersonSummary? = summary("city.person.\(personID).\(CityShared.shared.revision)") { (e: GameEngine) -> CityPersonSummary in
            CityPersonSummary(day: e.cityPersonCard(personID: personID))
        }
        return held?.day
    }

    func cityPlaceNow(_ placeID: String) -> CityPlaceRead? {
        let parts: [String] = placeID.split(separator: ".").map(String.init)
        guard parts.count > 2 else { return nil }
        return cityMapSummary(CityKey(countryCode: parts[0], cityID: parts[1]))?.read?.place(placeID)
    }
}

struct CityPersonCard: View {
    var personID: String
    var close: (() -> Void)? = nil
    @Environment(GameStore.self) private var store

    var body: some View {
        if let day = store.cityPersonDay(personID) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("\(day.person.name), \(day.person.age)").mbText(.name)
                        Text(home(day)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        if let work = day.workplaceID.flatMap({ store.cityPlaceNow($0)?.place.address }) {
                            Text("Works at \(work).").mbText(.caption, color: MB.inkSoft)
                        }
                    }
                    Spacer(minLength: MB.Space.s)
                    if let close {
                        Button(action: close) {
                            MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                                .frame(width: MB.Space.touch, height: MB.Space.touch)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityLabel("Close")
                        .accessibilityIdentifier("person-close")
                    }
                }
                ForEach(day.shopping) { (choice: PeopleShopChoice) in visit(choice) }
                if day.shopping.isEmpty {
                    Text("No shops within reach yet.").mbText(.caption, color: MB.inkSoft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("person-card")
        } else {
            Text("This person is not around right now.").mbText(.body, color: MB.inkSoft)
        }
    }

    private func home(_ day: PeopleDay) -> String {
        guard let street = store.cityPlaceNow(day.person.homeID)?.place.address else { return day.job + "." }
        return "\(day.job). Lives at \(street)."
    }

    private func visit(_ choice: PeopleShopChoice) -> some View {
        let place: CityPlaceRead? = store.cityPlaceNow(choice.shop.placeID)
        let mine: Bool = place?.status == .mine
        let street: String = place.map { ", " + $0.place.address } ?? ""
        return HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            MBIconView(.check, size: MB.Icon.s, color: mine ? MB.gain : MB.inkFaint)
            Text(mine ? "Your business, \(choice.shop.name)" : choice.shop.name + street).mbText(.body, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            Text(PeopleTuning.bundled.text(choice.reason)).mbText(.caption, color: MB.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }
}

struct CityResidentsPage: View {
    var placeID: String
    @Environment(GameStore.self) private var store
    @State private var shown: String?

    var body: some View {
        let people: [CityPerson] = store.engine?.cityResidents(homeID: placeID) ?? []
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if people.isEmpty {
                    Text("Nobody lives here.").mbText(.body, color: MB.inkSoft)
                }
                MBRowStack {
                    ForEach(people) { (person: CityPerson) in
                        VStack(alignment: .leading, spacing: MB.Space.s) {
                            Button { MBHaptics.play(.tick); shown = shown == person.id ? nil : person.id } label: {
                                MBRow(title: person.name, subtitle: "\(person.age)", chevron: true,
                                      leading: { MBIconView(.team, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                            }
                            .buttonStyle(MBRowButtonStyle())
                            .accessibilityIdentifier("resident-\(person.id)")
                            if shown == person.id { CityPersonCard(personID: person.id) }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .mbScreen(title: "Who lives here", subtitle: store.cityPlaceNow(placeID)?.place.address ?? "")
    }
}

struct CityWalkerCard: View {
    var selection: String
    var close: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let parts: [String] = selection.split(separator: "|").map(String.init)
        let people: [CityPerson] = parts.count == 3 ? store.engine?.cityResidents(homeID: parts[2]) ?? [] : []
        let index: Int = parts.count == 3 ? Int(parts[1]) ?? 0 : 0
        if people.isEmpty {
            HStack {
                Text("Someone passing through.").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Button("Close", action: close).buttonStyle(MBQuietButtonStyle(textOnly: true))
            }
        } else {
            CityPersonCard(personID: people[index % people.count].id, close: close)
        }
    }
}
