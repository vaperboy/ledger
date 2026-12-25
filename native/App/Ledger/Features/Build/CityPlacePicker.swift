import SwiftUI
import GameCore
import Businesses
import Simulation

struct CityPlacePicker: View {
    var need: CityPlaceNeed
    var choose: (CityPlaceChoice) -> Void

    var body: some View {
        CityMapView(key: CityKey(countryCode: need.countryCode, cityID: need.cityID), need: need, choose: choose)
            .coachAnchor(.cityPicker)
            .accessibilityIdentifier("city-picker")
    }
}

extension GameStore {
    func cityNeed(companyID: Int) -> CityPlaceNeed? {
        guard let engine, let company = engine.state.company(companyID), let trade = engine.data.catalog[company.type],
              let use = PremisesExtras.wantedPlaceKind(trade) else { return nil }
        return CityPlaceNeed(companyID: companyID, trade: company.type, use: use, cityID: company.cityID, countryCode: company.countryCode)
    }
}
