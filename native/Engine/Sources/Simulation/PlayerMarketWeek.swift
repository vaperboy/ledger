import Foundation
import GameCore
import Businesses
import ComputerPlayers
import PlayerMarket

enum PlayerMarketWeek {
    static let importStockWeeks = 2

    static func run(_ state: inout GameState, data: GameData) {
        let catalog = MarketCatalog(state: state, data: data)
        var world = state.marketWorld
        state.ensureComputerPlayers(world: &world, catalog: catalog)
        state.arriveMarketDeliveries(world: &world)
        state.expireMarketListings(world: &world)
        state.settleMarketLeases(world: &world)
        for profile in state.computerProfiles(catalog: catalog).sorted(by: { $0.id < $1.id }) {
            state.runComputerPlayer(profile, world: &world, catalog: catalog)
        }
        state.refreshImportOffers(world: &world, catalog: catalog)
        state.stockGovernmentMachineShopOnSideIDs(world: &world, catalog: catalog)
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
    mutating func takeDownMirroredGoodsListings(world: inout MarketWorld) {
        let attached = Set(serverGoodsMirror.localIDs.values)
        let taken = Set(world.market.listings.filter { $0.seller == playerOwner && $0.kind == .goods && attached.contains($0.id) }.map(\.id))
        guard !taken.isEmpty else { return }
        world.market.listings.removeAll { taken.contains($0.id) }
        var mirror = serverGoodsMirror
        mirror.localIDs = mirror.localIDs.filter { !taken.contains($0.value) }
        serverGoodsMirror = mirror
    }

    mutating func takeDownInventedGoodsListings(world: inout MarketWorld) {
        let mirrored = Set(serverGoodsMirror.localIDs.values)
        world.market.listings.removeAll {
            $0.kind == .goods && $0.seller != MarketFiller.owner && ComputerLandlords.isComputerPlayer($0.seller) && !mirrored.contains($0.id)
        }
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
        releaseEndedLocalListings(world.market)
    }

    mutating func refreshImportOffers(world: inout MarketWorld, catalog: MarketCatalog, onlyCountry: String? = nil) {
        let today = marketToday
        let mirrored = Set(serverGoodsMirror.localIDs.values)
        expireMarketListings(world: &world)
        takeDownInventedGoodsListings(world: &world)
        let record = rest[GoodsMarket.key] ?? .null
        for code in catalog.countryCodes where onlyCountry == nil || code == onlyCountry {
            var own: [GoodID: Int] = [:]
            var offered = Set<GoodID>()
            for index in world.market.listings.indices {
                let listing = world.market.listings[index]
                guard listing.kind == .goods, listing.countryCode == code, listing.isLive(on: today), let good = listing.good, !mirrored.contains(listing.id) else { continue }
                offered.insert(good)
                if listing.seller == MarketFiller.owner { own[good] = index }
            }
            for good in catalog.essentialGoods {
                guard let base = catalog.goodBase(good, countryCode: code), let list = catalog.listPrice(good, countryCode: code) else { continue }
                let physical = GoodsMarket.priceClass(of: good) != nil
                if physical && !GoodsMarket.mayOfferImport(self, good, countryCode: code) { continue }
                let price = CentRounding.cents(physical ? GoodsMarket.importPrice(record: record, good, countryCode: code, listPrice: list) : base)
                let quantity = max(1, catalog.weeklyDemand(good, countryCode: code) * PlayerMarketWeek.importStockWeeks)
                if let index = own[good] {
                    guard physical else { continue }
                    world.market.listings[index].unitPrice = price
                    world.market.listings[index].quantity = quantity
                    _ = ListingActions.renewInPlace(&world.market, listingID: world.market.listings[index].id, by: MarketFiller.owner, today: today)
                } else if physical || !offered.contains(good) {
                    let request = ListingRequest(seller: MarketFiller.owner, kind: .goods, countryCode: code, good: good, quantity: quantity, unitPrice: price, bandChecked: false)
                    _ = ListingActions.add(to: &world.market, request: request, today: today, basePrice: base)
                }
            }
        }
    }

    func importListing(of good: GoodID, countryCode: String, world: MarketWorld) -> Listing? {
        let today = marketToday
        return world.market.listings.first { $0.seller == MarketFiller.owner && $0.kind == .goods && $0.good == good && $0.countryCode == countryCode && $0.isLive(on: today) }
    }
}
