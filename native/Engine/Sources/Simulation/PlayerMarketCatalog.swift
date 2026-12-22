import Foundation
import GameCore
import Countries
import Businesses
import Production
import ComputerPlayers
import PlayerMarket

struct MarketCatalog {
    static let townSpendingPerMillion = 40_000.0
    static let fairRentShare = 0.0055

    private static let bundledProduction: ProductionCatalogue = {
        guard let catalogue = try? ProductionCatalogue.bundled() else { fatalError("production.json missing or invalid") }
        return catalogue
    }()

    let data: GameData
    let inflation: Double
    let regions: RegionTable
    let tariff = ShippingTariff()
    let production = MarketCatalog.bundledProduction

    init(state: GameState, data: GameData) {
        self.data = data
        inflation = state.economy.inflationIndex
        regions = RegionTable(book: data.countries)
    }

    var essentialGoods: [GoodID] { production.goods.map(\.id).sorted { $0.rawValue < $1.rawValue } }

    var countryCodes: [String] { data.countries.countries.map(\.code) }

    func costIndex(_ countryCode: String) -> Double { data.countries[countryCode]?.costIndex ?? 1 }

    func goodBase(_ good: GoodID, countryCode: String) -> Double? {
        production.good(good).map { $0.basePrice * costIndex(countryCode) * inflation }
    }

    func weeklyDemand(_ good: GoodID, countryCode: String) -> Int {
        guard let base = goodBase(good, countryCode: countryCode), base > 0, let country = data.countries[countryCode] else { return 1 }
        return max(1, Int(Self.townSpendingPerMillion * country.populationMillions * costIndex(countryCode) / base))
    }

    func modelBase(_ modelKey: String, countryCode: String) -> Double? {
        let parts = modelKey.split(separator: ".", maxSplits: 2).map(String.init)
        if parts.count == 3, parts[0] == "eq", let equipment = data.catalog[parts[1]]?.allEquipment.first(where: { $0.id == parts[2] }) {
            return equipment.cost * inflation * costIndex(countryCode)
        }
        if parts.count == 2, parts[0] == "veh", let vehicle = data.catalog.tables.vehicles[parts[1]] {
            return vehicle.price * inflation * costIndex(countryCode)
        }
        return nil
    }

    func modelName(_ modelKey: String) -> String {
        let parts = modelKey.split(separator: ".", maxSplits: 2).map(String.init)
        if parts.count == 3, parts[0] == "eq" { return data.catalog[parts[1]]?.allEquipment.first { $0.id == parts[2] }?.name ?? modelKey }
        if parts.count == 2, parts[0] == "veh" { return data.catalog.tables.vehicles[parts[1]]?.name ?? modelKey }
        return modelKey
    }

    func recipes(countryCode: String) -> [ProducerRecipe] {
        production.recipes.compactMap { recipe in
            guard let output = recipe.outputs.first else { return nil }
            let overhead = Double(recipe.workers) * recipe.hoursPerBatch * production.wagePerHour * costIndex(countryCode) * inflation
            return ProducerRecipe(output: output.good, outputPerBatch: max(1, Int(output.quantity)), inputs: recipe.inputs.map { RecipeInput(good: $0.good, quantity: max(1, Int($0.quantity))) },
                                  machine: recipe.machine, overheadCostPerBatch: CentRounding.cents(overhead))
        }
    }
}
