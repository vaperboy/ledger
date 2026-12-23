import Foundation
import GameCore
import Businesses
import Countries
import Property
import Production

struct BuildRules {
    let property: PropertyTuning
    let production: ProductionCatalogue
    let scale: Double

    static let propertyMoneyScale = 20.0

    private static let bundledProduction: ProductionCatalogue = {
        guard let catalogue = try? ProductionCatalogue.bundled() else { fatalError("production.json missing or invalid") }
        return catalogue
    }()

    init(state: GameState, data: GameData) {
        let home = data.countries.resolve(state.homeCountryCode, orHome: state.homeCountryCode)
        scale = home.costIndex
        property = PropertyTuning.bundled.scaled(by: scale * Self.propertyMoneyScale)
        production = Self.bundledProduction.scaled(by: scale, constructionGoodsBy: Self.propertyMoneyScale)
    }

    func cityRent(country: String, city: String, data: GameData) -> Double {
        data.countries[country]?.cities.first { $0.id == city }?.rent ?? 1
    }

    func cityRentLevel(country: String, city: String, data: GameData) -> Double {
        property.townRentLevel(cityRent: cityRent(country: country, city: city, data: data))
    }

    func tenancyRentLevel(of building: Building, data: GameData) -> Double {
        let country = building.plot.country, city = building.plot.city
        let level = cityRentLevel(country: country, city: city, data: data)
        guard case .rentedToTown(let tenancy) = building.use, tenancy.marketTerms == nil else { return level }
        return max(level, cityRent(country: country, city: city, data: data))
    }
}
