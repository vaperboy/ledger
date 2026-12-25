import SwiftUI
import GameCore
import Countries
import Property
import Simulation

private struct StayCentre: Identifiable {
    var key: CityKey
    var row: CityCentreRow
    var id: String { row.placeID }
}

struct AirStayCentres: View {
    var companyID: Int
    @Environment(GameStore.self) private var store
    @State private var found: [StayCentre] = []

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !found.isEmpty {
                Text("Units in shopping centres").mbText(.cardTitle)
                ForEach(found) { (centre: StayCentre) in row(centre) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: companyID) { await load() }
    }

    private func row(_ centre: StayCentre) -> some View {
        Button {
            MBHaptics.play(.tick)
            store.push(.sharedBuild(.centre(countryCode: centre.key.countryCode, cityID: centre.key.cityID, placeID: centre.row.placeID)))
        } label: {
            MBRow(title: centre.row.name, subtitle: "\(centre.row.address). \(centre.row.free) of \(centre.row.units) units free", chevron: true,
                  leading: { MBIconWell(icon: .storefront) })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("stay-centre-\(centre.row.placeID)")
    }

    private var cities: [CityKey] {
        guard let engine = store.engine else { return [] }
        var out: [CityKey] = []
        for company in engine.state.companies where companyID == 0 || company.id == companyID {
            let key = CityKey(countryCode: company.countryCode, cityID: company.cityID)
            if !company.cityID.isEmpty && engine.cityCentreCompanies(country: company.countryCode).contains(where: { $0.id == company.id }) && !out.contains(key) {
                out.append(key)
            }
        }
        return out
    }

    private func load() async {
        var all: [StayCentre] = []
        for key in cities {
            if case .loaded(let city) = await store.sharedBuildCity(key, cached: true) {
                all += city.centres.filter { (row: CityCentreRow) -> Bool in row.free > 0 }.map { StayCentre(key: key, row: $0) }
            }
        }
        found = all
    }
}
