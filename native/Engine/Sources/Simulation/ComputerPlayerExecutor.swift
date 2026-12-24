import Foundation
import GameCore
import Businesses
import ComputerPlayers
import PlayerMarket

extension GameState {
    @discardableResult
    mutating func executeComputerAction(_ planned: PlannedAction, profile: ComputerPlayerProfile, world: inout MarketWorld, catalog: MarketCatalog, recipes: [ProducerRecipe]) -> Bool {
        let owner = profile.owner
        let code = profile.homeCountryCode
        switch planned.action {
        case .listGoods(let good, let quantity, let price):
            return marketList(ListingRequest(seller: owner, kind: .goods, countryCode: code, good: good, quantity: quantity, unitPrice: price), world: &world, catalog: catalog, countsListedGoods: false).isSuccess
        case .listEquipment(let asset, let price):
            return marketList(ListingRequest(seller: owner, kind: .equipmentOrVehicle, countryCode: code, assets: [asset], unitPrice: price), world: &world, catalog: catalog).isSuccess
        case .listBuildingForRent(let asset, let rent, let term):
            return marketList(ListingRequest(seller: owner, kind: .buildingForRent, countryCode: code, assets: [asset], unitPrice: rent, leaseTermMonths: term), world: &world, catalog: catalog).isSuccess
        case .renewListing(let id):
            return marketRenew(listingID: id, by: owner, world: &world).isSuccess
        case .withdrawListing(let id):
            return marketWithdraw(listingID: id, by: owner, world: &world).isSuccess
        case .buyListing(let id, let quantity):
            let isGoods = world.market.listing(id)?.kind == .goods
            return marketBuy(listingID: id, buyer: owner, quantity: isGoods ? quantity : nil, buyerCountryCode: code, world: &world, catalog: catalog).isSuccess
        case .giveLeaseNotice(let id):
            return marketGiveNotice(leaseID: id, by: owner, world: &world).isSuccess
        case .evictTenant(let id):
            return marketEvict(leaseID: id, by: owner, world: &world).isSuccess
        case .startProduction(let output, let batches):
            guard let recipe = recipes.first(where: { $0.output == output }) else { return false }
            return produceForComputerPlayer(owner: owner, countryCode: code, recipe: recipe, batches: batches, world: &world)
        case .setBusinessPrice:
            return true
        }
    }

    private mutating func produceForComputerPlayer(owner: OwnerRef, countryCode: String, recipe: ProducerRecipe, batches: Int, world: inout MarketWorld) -> Bool {
        guard batches > 0 else { return false }
        for input in recipe.inputs where marketStock(of: owner, good: input.good, countryCode: countryCode) < input.quantity * batches { return false }
        let overhead = CentRounding.cents(recipe.overheadCostPerBatch * Double(batches))
        guard marketCash(of: owner, world: world) >= overhead else { return false }
        var inputCost = 0.0
        for input in recipe.inputs {
            inputCost += takeMarketStock(owner: owner, good: input.good, quantity: input.quantity * batches, countryCode: countryCode)
            GoodsMarket.usedAsInput(&self, input.good, countryCode, units: Double(input.quantity * batches))
        }
        adjustMarketCash(owner, by: -overhead, label: "Production", world: &world)
        world.productionSpent += overhead
        let produced = recipe.outputPerBatch * batches
        GoodsMarket.made(&self, recipe.output, countryCode, units: Double(produced))
        addMarketStock(owner: owner, good: recipe.output, quantity: produced, unitCost: CentRounding.cents((inputCost + overhead) / Double(max(1, produced))), countryCode: countryCode)
        return true
    }
}

extension Result {
    var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }
}
