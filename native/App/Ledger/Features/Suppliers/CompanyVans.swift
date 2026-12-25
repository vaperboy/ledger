import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct CompanyVansCard: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    struct Trip: Identifiable, Equatable {
        var id: String
        var title: String
        var progress: Int
    }

    static func trips(_ e: GameEngine, companyID: Int, minute: Int) -> [Trip] {
        guard let co = e.state.company(companyID) else { return [] }
        return e.deliveryVans(countryCode: co.countryCode, cityID: co.cityID, minute: minute).compactMap { van -> Trip? in
            guard let read = e.deliveryCard(tripID: van.trip.id, countryCode: co.countryCode, cityID: co.cityID),
                  read.companyID == companyID || read.senderCompanyID == companyID else { return nil }
            let from: String = read.fromName.isEmpty ? "" : read.fromName + " to "
            return Trip(id: van.trip.id, title: "\(read.units) \(read.unitName) of \(read.goodName.lowercased()), \(from)\(read.toName)", progress: van.progressPercent)
        }
    }

    static func line(_ owned: Int) -> String {
        owned == 0 ? "This business owns no van or truck" : owned.countText("van or truck", plural: "vans and trucks") + " owned"
    }

    var body: some View {
        if let e = store.engine {
            let owned: Int = CityMapLife.ownedVans(e, companyID: companyID)
            let now: DateComponents = Calendar.current.dateComponents([.hour, .minute], from: Date())
            let trips: [Trip] = Self.trips(e, companyID: companyID, minute: (now.hour ?? 0) * 60 + (now.minute ?? 0))
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Delivery vans").mbText(.overline, color: MB.inkSoft)
                Text(Self.line(owned)).mbText(.name)
                Text("Your own vans are on your streets on the map in working hours. Goods on the way show there as delivery vans too.")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                ForEach(trips) { (t: Trip) in
                    MBRow(title: t.title, subtitle: "On the road now") { Text(Figures.percentPoints(Double(t.progress), decimals: 0)).mbText(.rowFigure) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("suppliers-vans")
        }
    }
}
