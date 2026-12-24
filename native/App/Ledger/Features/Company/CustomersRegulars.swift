import SwiftUI
import GameCore
import Businesses
import Property
import Simulation

struct RegularsSummary: ScreenSummary {
    var footTraffic = false
    var read: PeopleRegularsRead?
}

struct CustomersRegulars: View {
    var company: Company
    @Environment(GameStore.self) private var store
    @State private var shown: String?

    private var key: CityKey { CityKey(countryCode: company.countryCode, cityID: company.cityID) }

    var body: some View {
        let held: RegularsSummary? = store.summary("regulars.\(company.id)") { (e: GameEngine) -> RegularsSummary in
            let kind: String = e.data.catalog[company.type]?.premisesKind ?? ""
            return RegularsSummary(footTraffic: Competition.isFootTraffic(kind), read: e.cityShopRegulars(companyID: company.id))
        }
        if let held, held.footTraffic {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Regulars").mbText(.name).accessibilityAddTraits(.isHeader)
                if let read = held.read {
                    list(read)
                } else {
                    Text("Open the map in the Build tab to place this business and see who comes here.").mbText(.body, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("customers-regulars")
            .task { await CityShared.shared.load(key) }
        }
    }

    @ViewBuilder private func list(_ read: PeopleRegularsRead) -> some View {
        Text(headline(read)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        MBRowStack {
            ForEach(read.shown.prefix(5)) { (regular: PeopleRegular) in
                entry(regular.person, note: regular.broughtFriend ? "Brought a friend" : regular.happy ? "Happy" : "Comes often",
                      tint: regular.happy ? MB.gain : MB.inkSoft)
            }
            ForEach(read.shownLost.prefix(4)) { (lost: PeopleLostRegular) in
                entry(lost.person, note: "Stopped: " + PeopleTuning.bundled.text(lost.reason).lowercased(), tint: MB.loss)
            }
        }
    }

    private func headline(_ read: PeopleRegularsRead) -> String {
        if read.count == 0 && read.lostCount == 0 { return "Nobody lives near enough to be a regular yet." }
        var parts: [String] = [read.count.countText("regular")]
        if read.friends > 0 { parts.append("\(read.friends) told a friend") }
        if read.lostCount > 0 { parts.append("\(read.lostCount) stopped coming") }
        return parts.joined(separator: ", ") + "."
    }

    private func entry(_ person: CityPerson, note: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button { MBHaptics.play(.tick); shown = shown == person.id ? nil : person.id } label: {
                MBRow(title: person.name, subtitle: "\(person.age)", chevron: true,
                      leading: { MBIconView(.team, size: MB.Icon.m, color: MB.brass) },
                      trailing: { Text(note).mbText(.caption, color: tint).multilineTextAlignment(.trailing) })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("regular-\(person.id)")
            if shown == person.id { CityPersonCard(personID: person.id) }
        }
    }
}
