import Foundation
import GameCore
import Businesses
import Countries
import Property
import Production
import PlayerMarket

struct BuildRules {
    let property: PropertyTuning
    let production: ProductionCatalogue
    let scale: Double
    private let state: GameState
    private let countries: CountryBook
    let data: GameData
    let marketPrices: [GoodID: Double]
    let autoSell: Set<GoodID>


    private static let bundledProduction: ProductionCatalogue = {
        guard let catalogue = try? ProductionCatalogue.bundled() else { fatalError("production.json missing or invalid") }
        return catalogue
    }()

    init(state: GameState, data: GameData) {
        let home = data.countries.resolve(state.homeCountryCode, orHome: state.homeCountryCode)
        scale = home.costIndex
        production = Self.bundledProduction.scaled(by: scale)
        self.state = state
        countries = data.countries
        self.data = data
        var tuning = PropertyTuning.bundled.scaled(by: scale)
        for good in production.constructionGoods {
            let list = good.basePrice * state.economy.inflationIndex
            tuning.materialPrices[good.id.rawValue] = GoodsMarket.price(state, good.id, countryCode: state.homeCountryCode, listPrice: list)
        }
        property = tuning
        marketPrices = Dictionary(uniqueKeysWithValues: production.goods.map {
            ($0.id, GoodsMarket.price(state, $0.id, countryCode: state.homeCountryCode, listPrice: $0.basePrice * state.economy.inflationIndex))
        })
        autoSell = GoodsMarket.autoSellGoods(state)
    }

    func materialListPrice(_ good: GoodID, in country: String) -> Double {
        let index = countries.resolve(country, orHome: state.homeCountryCode).costIndex
        return (Self.bundledProduction.good(good)?.basePrice ?? 0) * index * state.economy.inflationIndex
    }

    func property(in country: String) -> PropertyTuning {
        guard country != state.homeCountryCode else { return property }
        var tuning = property
        for good in production.constructionGoods {
            tuning.materialPrices[good.id.rawValue] = GoodsMarket.price(state, good.id, countryCode: country, listPrice: materialListPrice(good.id, in: country))
        }
        return tuning
    }

    func importPrice(_ good: GoodID, in country: String) -> Double {
        CentRounding.cents(GoodsMarket.importPrice(state, good, countryCode: country, listPrice: materialListPrice(good, in: country)))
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
