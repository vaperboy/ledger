import Foundation
import GameCore
import Countries
import Businesses
import Production

public struct TouchedCompany: Equatable, Sendable, Identifiable, Hashable {
    public var id: Int
    public var name: String
    public var buys: [GoodID]
    public var makes: [GoodID]
}

public struct CountryReach: Equatable, Sendable, Identifiable, Hashable {
    public var id: Int
    public var name: String
    public var salesChange: Double
}

public extension GameEngine {
    func companiesTouched(goods: [String], countryCode: String) -> [TouchedCompany] {
        let wanted = Set(goods.map { GoodID(rawValue: $0) })
        let production = MarketCatalog(state: state, data: data).production
        return state.liveCompanies.filter { $0.countryCode == countryCode }.compactMap { co in
            var buys: [GoodID] = state.supplierNeeds(of: co, data: data).map(\.good).filter { wanted.contains($0) }
            var makes: [GoodID] = []
            if FarmFactory.handles(co.type) {
                for line in FarmFactory.lines(state, companyID: co.id) {
                    guard let recipe = production.recipe(line.recipeID) else { continue }
                    for good in recipe.inputs.map(\.good) where wanted.contains(good) && !buys.contains(good) { buys.append(good) }
                    for good in recipe.outputs.map(\.good) where wanted.contains(good) && !makes.contains(good) { makes.append(good) }
                }
            }
            return buys.isEmpty && makes.isEmpty ? nil : TouchedCompany(id: co.id, name: co.name, buys: buys, makes: makes)
        }
    }

    func countryReach(_ countryCode: String) -> [CountryReach] {
        guard let economy = countryEconomy(countryCode) else { return [] }
        return state.liveCompanies.filter { $0.countryCode == countryCode }.map { co in
            let family = data.catalog[co.type]?.family ?? ""
            return CountryReach(id: co.id, name: co.name, salesChange: (economy.demand - 1) * data.balance.sensitivity(trade: co.type, family: family))
        }
    }

    func madeHereRecipe(_ good: GoodID) -> String? {
        MarketCatalog(state: state, data: data).production.recipes.first { recipe in recipe.outputs.contains { $0.good == good } }?.id
    }
}
