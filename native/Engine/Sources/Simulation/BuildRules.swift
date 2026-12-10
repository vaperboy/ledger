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

    func cityRentLevel(country: String, city: String, data: GameData) -> Double {
        data.countries[country]?.cities.first { $0.id == city }?.rent ?? 1
    }
}
