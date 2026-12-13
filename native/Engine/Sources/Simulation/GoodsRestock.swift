import Foundation
import GameCore
import Businesses
import PlayerMarket

enum GoodsRestock {
    static func run(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        guard s.companies.indices.contains(i), s.companies[i].status == .open, GoodsFlow.plan(s.companies[i]) != nil else { return }
        let code = s.companies[i].countryCode
        let catalog = MarketCatalog(state: s, data: data)
        var world = s.marketWorld
        s.ensureComputerPlayers(world: &world, catalog: catalog)
        var budget = GoodsFlow.restockBudget(s, s.companies[i], data: data)
        let incoming = s.marketGoodsInTransit(to: s.playerOwner, world: world)
        let w = World(state: s, data: data)
        var targets: [GoodID: Double] = [:]
        for co in s.companies where co.status == .open && co.countryCode == code {
            guard let plan = GoodsFlow.plan(co), let bd = data.catalog[co.type] else { continue }
            let value = GoodsFlow.weeklyNeed(co, bd, w) * GoodsFlow.coverWeeks(co)
            for need in GoodsFlow.needs(valueAtReference: value, plan: plan, co, w) { targets[need.good, default: 0] += need.quantity }
        }
        for good in targets.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
            let held = s.marketStockQuantity(of: s.playerOwner, good: good, countryCode: code) + Double(incoming[good] ?? 0)
            let missing = Int((targets[good, default: 0] - held).rounded(.up))
            guard missing > 0, budget > 0 else { continue }
            let paid = s.buyGoodsOnMarket(good: good, quantity: missing, countryCode: code, budget: budget, world: &world, catalog: catalog)
            budget -= paid
            s.companies[i].inventory += paid
        }
        s.marketWorld = world
    }
}

extension GameState {
    mutating func buyOpeningGoodsOnMarket(businessID: Int, data: GameData) -> Double {
        guard let co = company(businessID), let bd = data.catalog[co.type], let plan = GoodsFlow.plan(co) else { return 0 }
        let w = World(state: self, data: data)
        let value = GoodsFlow.openingValue(co, bd, w) * OpeningChecklist.openingStockShare(co)
        let catalog = MarketCatalog(state: self, data: data)
        var world = marketWorld
        ensureComputerPlayers(world: &world, catalog: catalog)
        var budget = max(0, cash)
        var spent = 0.0
        for need in GoodsFlow.needs(valueAtReference: value, plan: plan, co, w) {
            let missing = Int((need.quantity - marketStockQuantity(of: playerOwner, good: need.good, countryCode: co.countryCode)).rounded(.up))
            guard missing > 0, budget > 0 else { continue }
            let paid = buyGoodsOnMarket(good: need.good, quantity: missing, countryCode: co.countryCode, budget: budget, world: &world, catalog: catalog, forBusiness: businessID)
            budget -= paid
            spent += paid
        }
        marketWorld = world
        return spent
    }

    mutating func buyGoodsOnMarket(good: GoodID, quantity: Int, countryCode: String, budget: Double, world: inout MarketWorld, catalog: MarketCatalog, forBusiness businessID: Int? = nil) -> Double {
        let cashBefore = cash
        let deliveriesBefore = world.deliveries.count
        var remaining = quantity
        var attempts = 0
        while remaining > 0, attempts < 8 {
            attempts += 1
            var offers = cheapestGoodsOffers(good: good, countryCode: countryCode, world: world)
            if offers.isEmpty {
                fillMissingOffers(world: &world, catalog: catalog, onlyCountry: countryCode)
                offers = cheapestGoodsOffers(good: good, countryCode: countryCode, world: world)
            }
            guard let offer = offers.first else { break }
            let affordable = Int((budget - (cashBefore - cash)) / offer.unitPrice)
            let amount = min(remaining, offer.quantity, affordable)
            guard amount > 0 else { break }
            guard case .success = marketBuy(listingID: offer.id, buyer: playerOwner, quantity: amount, buyerCountryCode: countryCode, world: &world, catalog: catalog) else { break }
            remaining -= amount
        }
        for index in world.deliveries.indices where index >= deliveriesBefore {
            world.deliveries[index].arrivesOnDay = marketToday
            world.deliveries[index].forBusiness = businessID
        }
        arriveMarketDeliveries(world: &world)
        return cashBefore - cash
    }

    private func cheapestGoodsOffers(good: GoodID, countryCode: String, world: MarketWorld) -> [Listing] {
        let today = marketToday
        return world.market.listings
            .filter { $0.kind == .goods && $0.good == good && $0.countryCode == countryCode && $0.seller != playerOwner && $0.isLive(on: today) && $0.quantity > 0 }
            .sorted { ($0.unitPrice, $0.id) < ($1.unitPrice, $1.id) }
    }
}
