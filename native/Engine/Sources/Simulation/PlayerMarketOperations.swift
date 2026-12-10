import Foundation
import GameCore
import Businesses
import PlayerMarket

extension GameState {
    private func marketState(_ world: MarketWorld) -> MarketState {
        var market = world.market
        market.leases = leases
        market.nextLeaseID = max(market.nextLeaseID, nextID + 1)
        return market
    }

    private mutating func claimLeaseIDs(_ market: MarketState) {
        nextID = max(nextID, market.nextLeaseID - 1)
    }

    private func validateListing(_ request: ListingRequest, world: MarketWorld, today: Int, countsListedGoods: Bool) -> MarketError? {
        let seller = request.seller
        let isFiller = seller == MarketFiller.owner
        if request.kind == .goods, let good = request.good, !isFiller {
            var listed = 0
            let listings = world.market.listings
            if countsListedGoods { for index in listings.indices where listings[index].seller == seller && listings[index].good == good && listings[index].kind == .goods && listings[index].countryCode == request.countryCode && listings[index].isLive(on: today) {
                listed += listings[index].quantity
            } }
            if marketStock(of: seller, good: good, countryCode: request.countryCode) - listed < request.quantity { return .notEnoughStock }
        }
        for ref in request.assets + (request.bundle?.movingAssets ?? []) {
            guard let record = holdings.record(ref), record.owner == seller else { return .notOwned }
            if (record.detail[MarketHoldingDetail.arrival]?.int ?? 0) > today { return .inTransit }
            if request.bundle == nil, request.kind != .equipmentOrVehicle, record.usedBy != nil, ref.kind != .employmentContract { return .assetNotIdle }
            if request.bundle == nil, securedBalance(on: ref) > 0 { return .securedAsset }
        }
        return nil
    }

    mutating func marketList(_ request: ListingRequest, world: inout MarketWorld, catalog: MarketCatalog, soldCompanyID: Int? = nil, countsListedGoods: Bool = true) -> Result<Int, MarketError> {
        let today = marketToday
        var request = request
        if let problem = validateListing(request, world: world, today: today, countsListedGoods: countsListedGoods) { return .failure(problem) }
        if request.kind == .equipmentOrVehicle {
            guard let ref = request.assets.first, tagMachineModel(ref) != nil else { return .failure(.unknownModel) }
            request.good = tagMachineModel(ref)
            request.ageYears = marketAgeYears(ref)
        }
        guard let base = marketBasePrice(kind: request.kind, good: request.good, assets: request.assets, bundle: request.bundle, countryCode: request.countryCode, catalog: catalog) else {
            return .failure(request.kind == .equipmentOrVehicle ? .unknownModel : .noValue)
        }
        world.market.leases = leases
        world.market.nextLeaseID = max(world.market.nextLeaseID, nextID + 1)
        defer { world.market.leases = [] }
        switch ListingActions.add(to: &world.market, request: request, today: today, basePrice: base) {
        case .failure(let error):
            return .failure(error)
        case .success(let id):
            claimLeaseIDs(world.market)
            if let soldCompanyID { world.businessListings[id] = soldCompanyID }
            return .success(id)
        }
    }

    @discardableResult
    mutating func tagMachineModel(_ ref: AssetRef) -> GoodID? {
        guard let record = holdings.record(ref) else { return nil }
        if let key = record.detail[MarketHoldingDetail.model]?.string, !key.isEmpty { return GoodID(rawValue: key) }
        if ref.kind == .vehicle, let model = record.detail["model"]?.string, !model.isEmpty {
            let key = ModelKey.vehicle(modelID: model)
            setBuildingDetail(ref, MarketHoldingDetail.model, .string(key))
            return GoodID(rawValue: key)
        }
        if ref.kind == .equipment, let line = record.detail[MachineDetail.line]?.string, let businessID = record.usedBy, let trade = company(businessID)?.type {
            let key = ModelKey.equipment(trade: trade, equipmentID: line)
            setBuildingDetail(ref, MarketHoldingDetail.model, .string(key))
            return GoodID(rawValue: key)
        }
        return nil
    }

    mutating func marketRenew(listingID: Int, by party: OwnerRef, world: inout MarketWorld) -> Result<Void, MarketError> {
        switch ListingActions.renew(state: marketState(world), listingID: listingID, by: party, today: marketToday) {
        case .failure(let error): return .failure(error)
        case .success(let outcome): applyMarketOutcome(outcome, world: &world); return .success(())
        }
    }

    mutating func marketWithdraw(listingID: Int, by party: OwnerRef, world: inout MarketWorld) -> Result<Void, MarketError> {
        switch ListingActions.withdraw(state: marketState(world), listingID: listingID, by: party) {
        case .failure(let error): return .failure(error)
        case .success(let outcome):
            world.businessListings[listingID] = nil
            applyMarketOutcome(outcome, world: &world)
            return .success(())
        }
    }

    func buyerLogistics(_ buyer: OwnerRef, countryCode: String, catalog: MarketCatalog) -> BuyerLogistics {
        let trucks = holdings.held(by: buyer, kind: .vehicle).contains { catalog.data.catalog.tables.vehicles[$0.detail["model"]?.string ?? ""]?.kind == "truck" }
        let warehouse = holdings.held(by: buyer, kind: .building).contains { ($0.detail[BuildingDetail.placeKind]?.string == "warehouse" || $0.detail["bk"]?.string == "warehouse") && ($0.detail[BuildingDetail.country]?.string ?? homeCountryCode) == countryCode }
        return BuyerLogistics(ownsTrucksInDestination: trucks, ownsWarehouseInDestination: warehouse)
    }

    private func sellerStillHolds(_ listing: Listing) -> Bool {
        if listing.seller == MarketFiller.owner { return true }
        if listing.kind == .goods, let good = listing.good {
            return marketStock(of: listing.seller, good: good, countryCode: listing.countryCode) >= listing.quantity
        }
        return listing.allAssets.allSatisfy { holdings.record($0)?.owner == listing.seller || lease(on: $0) != nil }
    }

    mutating func marketBuy(listingID: Int, buyer: OwnerRef, quantity: Int?, buyerCountryCode: String, world: inout MarketWorld, catalog: MarketCatalog) -> Result<Void, MarketError> {
        guard let listing = world.market.listing(listingID) else { return .failure(.listingNotFound) }
        guard sellerStillHolds(listing) else {
            world.market.listings.removeAll { $0.id == listingID }
            return .failure(.listingExpired)
        }
        guard let base = marketBasePrice(of: listing, catalog: catalog) else { return .failure(.noValue) }
        let request = BuyRequest(listingID: listingID, buyer: buyer, quantity: quantity, buyerFunds: marketCash(of: buyer, world: world), today: marketToday,
                                 buyerCountryCode: buyerCountryCode, regions: catalog.regions,
                                 logistics: buyerLogistics(buyer, countryCode: buyerCountryCode, catalog: catalog), tariff: catalog.tariff, basePrice: base)
        let market = marketState(world)
        switch BuyAction.buy(state: market, request: request) {
        case .failure(let error):
            return .failure(error)
        case .success(var outcome):
            claimLeaseIDs(outcome.state)
            if listing.kind != .goods && listing.kind != .equipmentOrVehicle, let trade = outcome.state.trades.last {
                outcome.state.trades.removeLast()
                world.addItemSale(trade)
            }
            let soldCompany = listing.kind == .wholeBusiness ? world.businessListings[listingID] : nil
            if listing.kind == .wholeBusiness { world.businessListings[listingID] = nil }
            if listing.kind == .wholeBusiness { releaseLeasedPremises(of: listing) }
            applyMarketOutcome(outcome, world: &world, soldCompanyID: soldCompany)
            return .success(())
        }
    }

    private mutating func releaseLeasedPremises(of listing: Listing) {
        guard let bundle = listing.bundle else { return }
        for id in bundle.leaseIDs {
            guard let lease = leases.first(where: { $0.id == id }) else { continue }
            try? holdings.unassign(lease.building)
        }
    }

    mutating func marketGiveNotice(leaseID: Int, by party: OwnerRef, world: inout MarketWorld) -> Result<Void, MarketError> {
        switch LeaseActions.giveNotice(state: marketState(world), leaseID: leaseID, by: party, today: marketToday) {
        case .failure(let error): return .failure(error)
        case .success(let outcome): applyMarketOutcome(outcome, world: &world); return .success(())
        }
    }

    mutating func marketEvict(leaseID: Int, by party: OwnerRef, world: inout MarketWorld) -> Result<Void, MarketError> {
        switch LeaseActions.evict(state: marketState(world), leaseID: leaseID, by: party) {
        case .failure(let error): return .failure(error)
        case .success(let outcome): applyMarketOutcome(outcome, world: &world); return .success(())
        }
    }
}
