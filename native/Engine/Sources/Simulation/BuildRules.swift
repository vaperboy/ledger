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


    private static let bundledProduction: ProductionCatalogue = {
        guard let catalogue = try? ProductionCatalogue.bundled() else { fatalError("production.json missing or invalid") }
        return catalogue
    }()

    init(state: GameState, data: GameData) {
        let home = data.countries.resolve(state.homeCountryCode, orHome: state.homeCountryCode)
        scale = home.costIndex
        production = Self.bundledProduction.scaled(by: scale)
        var tuning = PropertyTuning.bundled.scaled(by: scale)
        for good in production.constructionGoods {
            let list = good.basePrice * state.economy.inflationIndex
            tuning.materialPrices[good.id.rawValue] = GoodsMarket.price(state, good.id, countryCode: state.homeCountryCode, listPrice: list)
        }
        property = tuning
    }

    func cityRentLevel(country: String, city: String, data: GameData) -> Double {
        data.countries[country]?.cities.first { $0.id == city }?.rent ?? 1
    }
}
