import Foundation
import GameCore
import Businesses
import ComputerPlayers
import PlayerMarket

enum PlayerMarketWeek {
    static let fillerQuantityWeeks = 2

    static func run(_ state: inout GameState, data: GameData) {
        let catalog = MarketCatalog(state: state, data: data)
        var world = state.marketWorld
        state.ensureComputerPlayers(world: &world, catalog: catalog)
        state.arriveMarketDeliveries(world: &world)
        state.takeDownOwnGoodsListings(world: &world)
        state.expireMarketListings(world: &world)
        state.settleMarketLeases(world: &world)
        for profile in state.computerProfiles(catalog: catalog).sorted(by: { $0.id < $1.id }) {
            state.runComputerPlayer(profile, world: &world, catalog: catalog)
        }
        state.fillMissingOffers(world: &world, catalog: catalog)
        state.stockGovernmentMachineShop(for: state.companies.filter { $0.status == .setup || $0.status == .open }, world: &world, catalog: catalog)
        state.marketWorld = world
    }

    static func arrive(_ state: inout GameState) {
        guard case .number(let next)? = state.rest[StateKey.playerMarketNextDelivery], Int(next) <= state.marketToday else { return }
        var world = state.marketWorld
        let before = world.deliveries.count
        state.arriveMarketDeliveries(world: &world)
        if world.deliveries.count != before { state.marketWorld = world }
    }
}

extension GameState {
    mutating func takeDownOwnGoodsListings(world: inout MarketWorld) {
        let taken = Set(world.market.listings.filter { $0.seller == playerOwner && $0.kind == .goods }.map(\.id))
        guard !taken.isEmpty else { return }
        world.market.listings.removeAll { taken.contains($0.id) }
        var mirror = serverGoodsMirror
        mirror.localIDs = mirror.localIDs.filter { !taken.contains($0.value) }
        serverGoodsMirror = mirror
    }

    mutating func runComputerPlayer(_ profile: ComputerPlayerProfile, world: inout MarketWorld, catalog: MarketCatalog) {
        let recipes = catalog.recipes(countryCode: profile.homeCountryCode)
        let (holdings, references) = computerHoldings(profile, world: world, catalog: catalog)
        let view = computerMarketView(countryCode: profile.homeCountryCode, world: world, catalog: catalog, assetReferences: references)
        let plan = ComputerPlayerPlanner.plan(profile: profile, holdings: holdings, market: view, recipes: recipes, seed: seed)
        for planned in plan {
            executeComputerAction(planned, profile: profile, world: &world, catalog: catalog, recipes: recipes)
        }
    }

    mutating func expireMarketListings(world: inout MarketWorld) {
        var market = world.market
        market.leases = leases
        let expired = ListingActions.expire(state: market, today: marketToday)
        applyMarketOutcome(MarketOutcome(state: expired.state, effects: expired.effects), world: &world)
    }

    mutating func fillMissingOffers(world: inout MarketWorld, catalog: MarketCatalog, onlyCountry: String? = nil) {
        let today = marketToday
        let mirrored = Set(serverGoodsMirror.localIDs.values)
        expireMarketListings(world: &world)
        for code in catalog.countryCodes where onlyCountry == nil || code == onlyCountry {
            var prices: [GoodID: Double] = [:]
            for good in catalog.essentialGoods { prices[good] = catalog.goodBase(good, countryCode: code) }
            let missing = MissingOfferFiller.goodsWithoutOffer(state: world.market, countryCode: code, essentialGoods: catalog.essentialGoods, today: today, ignoring: mirrored)
            guard !missing.isEmpty else { continue }
            let quantities = Dictionary(uniqueKeysWithValues: missing.map { ($0, max(1, catalog.weeklyDemand($0, countryCode: code) * PlayerMarketWeek.fillerQuantityWeeks)) })
            let filled = MissingOfferFiller.fill(state: world.market, countryCode: code, essentialGoods: catalog.essentialGoods, basePrices: prices, filler: MarketFiller.owner,
                                                 quantity: 1, quantities: quantities, today: today, ignoring: mirrored)
            world.market = filled.state
        }
    }
}
