import Foundation
import GameCore
import Businesses
import PlayerMarket

public enum GovernmentMachineShop {
    public static let maxPerOrder = 20
}

extension GameState {
    mutating func stockGovernmentMachineShopOnSideIDs(for stand: [Company]? = nil, only equipmentID: String? = nil, world: inout MarketWorld, catalog: MarketCatalog) {
        let mainNext = nextID
        let leaseNext = world.market.nextLeaseID
        nextID = rest["shopID"]?.int ?? 1_000_000_000
        stockGovernmentMachineShop(for: stand ?? companies.filter { $0.status == .setup || $0.status == .open }, only: equipmentID, world: &world, catalog: catalog)
        rest["shopID"] = .number(Double(nextID))
        nextID = mainNext
        world.market.nextLeaseID = leaseNext
    }

    mutating func stockGovernmentMachineShop(for shoppers: [Company], only equipmentID: String? = nil, world: inout MarketWorld, catalog: MarketCatalog) {
        let today = marketToday
        var offered = Set<String>()
        var listedAssets = Set<AssetRef>()
        for listing in world.market.listings {
            listedAssets.formUnion(listing.allAssets)
            if listing.kind == .equipmentOrVehicle, listing.seller == MarketFiller.owner, listing.isLive(on: today), let good = listing.good { offered.insert(listing.countryCode + "|" + good.rawValue) }
        }
        for index in world.market.listings.indices {
            let listing = world.market.listings[index]
            guard listing.kind == .equipmentOrVehicle, listing.seller == MarketFiller.owner, listing.ageYears == 0, let key = listing.good?.rawValue,
                  let base = catalog.modelBase(key, countryCode: listing.countryCode) else { continue }
            world.market.listings[index].unitPrice = ItemMarket.newPrice(self, model: key, countryCode: listing.countryCode, catalogue: UsedPrice.fromBase(base, ageYears: 0), otherwise: listing.unitPrice)
        }
        var shelf: [String: [AssetRef]] = [:]
        for record in holdings.held(by: MarketFiller.owner, kind: .equipment) + holdings.held(by: MarketFiller.owner, kind: .vehicle) where !listedAssets.contains(record.ref) {
            guard let key = record.detail[MarketHoldingDetail.model]?.string, record.detail["src"]?.string != "used" else { continue }
            shelf[key, default: []].append(record.ref)
        }
        for company in shoppers {
            guard let trade = catalog.data.catalog[company.type] else { continue }
            for spec in (equipmentID == nil ? trade.equipment : trade.allEquipment) where spec.cost > 0 && spec.id != "fit" && (equipmentID == nil || spec.id == equipmentID) {
                let keys = spec.vehicleModels.map { $0.map { ModelKey.vehicle(modelID: $0) } } ?? [ModelKey.equipment(trade: trade.id, equipmentID: spec.id)]
                for key in keys where !offered.contains(company.countryCode + "|" + key) {
                    guard let base = catalog.modelBase(key, countryCode: company.countryCode) else { continue }
                    let unit = ItemMarket.newPrice(self, model: key, countryCode: company.countryCode, catalogue: UsedPrice.fromBase(base, ageYears: 0),
                                                   otherwise: world.market.referencePrice(countryCode: company.countryCode, subject: .model(key), basePrice: base, ageYears: 0))
                    let reused = shelf[key]?.popLast()
                    let ref = reused ?? addMakerMachine(spec: spec, key: key, unitPrice: unit, company: company, data: catalog.data)
                    let request = ListingRequest(seller: MarketFiller.owner, kind: .equipmentOrVehicle, countryCode: company.countryCode, assets: [ref], unitPrice: unit, bandChecked: false)
                    switch marketList(request, world: &world, catalog: catalog) {
                    case .success: offered.insert(company.countryCode + "|" + key)
                    case .failure: if reused == nil { try? holdings.remove(ref) }
                    }
                }
            }
        }
    }

    mutating func stockGovernmentMachineShopForPlayer(data: GameData) {
        let catalog = MarketCatalog(state: self, data: data)
        var world = marketWorld
        stockGovernmentMachineShopOnSideIDs(world: &world, catalog: catalog)
        marketWorld = world
    }

    mutating func stockGovernmentMachineOffer(tradeID: String, equipmentID: String, countryCode: String, data: GameData) {
        let catalog = MarketCatalog(state: self, data: data)
        var world = marketWorld
        let shopper = Company(raw: ["type": .string(tradeID), "country": .string(countryCode), "st": "setup"])
        stockGovernmentMachineShopOnSideIDs(for: [shopper], only: equipmentID, world: &world, catalog: catalog)
        marketWorld = world
    }
}

public extension GameEngine {
    mutating func stockGovernmentMachineShop() {
        update { s, d, _ in s.stockGovernmentMachineShopForPlayer(data: d) }
    }
}


public extension GameEngine {
    static func machineOfferMatches(_ row: MarketListingRow, tradeID: String, spec: EquipmentSpec) -> Bool {
        let parts = (row.good?.rawValue ?? "").split(separator: ".", maxSplits: 2).map(String.init)
        switch parts.count {
        case 3: return parts[1] == tradeID && parts[2] == spec.id
        case 2: return (spec.vehicleModels ?? []).contains(parts[1])
        default: return false
        }
    }

    mutating func machineOffers(tradeID: String, equipmentID: String, countryCode: String) -> [MarketListingRow] {
        guard let spec = data.catalog[tradeID]?.allEquipment.first(where: { $0.id == equipmentID }) else { return [] }
        func found() -> [MarketListingRow] {
            marketListings(kind: .equipmentOrVehicle, countryCode: countryCode).filter { !$0.isMine && Self.machineOfferMatches($0, tradeID: tradeID, spec: spec) && $0.unitPrice > 0 }
        }
        if found().isEmpty { update { s, d, _ in s.stockGovernmentMachineOffer(tradeID: tradeID, equipmentID: equipmentID, countryCode: countryCode, data: d) } }
        return found()
    }
}


extension GameState {
    mutating func restockShopUnit(like listingID: Int, world: inout MarketWorld, catalog: MarketCatalog) -> Int? {
        guard let listing = world.market.listing(listingID), listing.seller == MarketFiller.owner, listing.kind == .equipmentOrVehicle,
              let source = listing.assets.first, let record = holdings.record(source) else { return nil }
        let ref = addHolding(source.kind, owner: MarketFiller.owner, detail: record.detail)
        setBuildingDetail(ref, source.kind == .vehicle ? "id" : MachineDetail.unit, .number(Double(ref.id)))
        let request = ListingRequest(seller: MarketFiller.owner, kind: .equipmentOrVehicle, countryCode: listing.countryCode, assets: [ref], unitPrice: listing.unitPrice, bandChecked: false)
        switch marketList(request, world: &world, catalog: catalog) {
        case .success(let id): return id
        case .failure:
            try? holdings.remove(ref)
            return nil
        }
    }
}

public extension GameEngine {
    func machineGroup(of listingID: Int) -> [Int] {
        let market = state.marketWorld.market
        guard let listing = market.listing(listingID), listing.kind == .equipmentOrVehicle, listing.seller != MarketFiller.owner else { return [listingID] }
        let today = state.marketToday
        let mine = listing.seller == state.playerOwner
        return market.listings.filter {
            $0.kind == .equipmentOrVehicle && $0.good == listing.good && $0.countryCode == listing.countryCode && $0.unitPrice == listing.unitPrice && $0.ageYears == listing.ageYears
                && $0.assets.count == 1 && $0.seller != MarketFiller.owner && ($0.seller == state.playerOwner) == mine && $0.isLive(on: today)
        }.map(\.id).sorted()
    }

    func machineBuyLimit(listingID: Int, room: Int? = nil) -> Int {
        guard let listing = state.marketWorld.market.listing(listingID), listing.kind == .equipmentOrVehicle else { return 1 }
        let stock = listing.seller == MarketFiller.owner ? GovernmentMachineShop.maxPerOrder : machineGroup(of: listingID).count
        let affordable = listing.unitPrice > 0 ? Int(saturating: (state.cash / listing.unitPrice).rounded(.down)) : stock
        let limit = min(stock, max(1, affordable))
        return max(1, min(limit, room ?? limit))
    }

    @discardableResult
    mutating func buyMachines(listingID: Int, quantity: Int, room: Int? = nil) -> MarketActionResult {
        guard quantity >= 1 else { return .refused("Choose how many.") }
        guard let listing = state.marketWorld.market.listing(listingID), listing.kind == .equipmentOrVehicle else { return .refused(MarketError.listingNotFound.refusalText) }
        guard listing.seller != state.playerOwner else { return .refused(MarketError.buyerIsSeller.refusalText) }
        if let room, quantity > room { return .refused(room <= 0 ? "There is no room for more." : "There is room for \(room) more.") }
        let shop = listing.seller == MarketFiller.owner
        let group = machineGroup(of: listingID)
        guard quantity <= (shop ? GovernmentMachineShop.maxPerOrder : group.count) else { return .refused(MarketError.quantityUnavailable.refusalText) }
        let total = CentRounding.cents(listing.unitPrice * Double(quantity))
        guard state.cash >= total else { return .refused(MarketError.insufficientFunds(needed: total).refusalText) }
        let snapshot = self
        var current = listingID
        for step in 0..<quantity {
            var target = shop ? current : group[step]
            if shop {
                var restocked: Int?
                let source = current
                update { s, d, _ in
                    let catalog = MarketCatalog(state: s, data: d)
                    var world = s.marketWorld
                    restocked = s.restockShopUnit(like: source, world: &world, catalog: catalog)
                    s.marketWorld = world
                }
                guard let next = restocked else {
                    self = snapshot
                    return .refused("The shop could not get that many.")
                }
                target = current
                current = next
            }
            let result = buyFromMarket(listingID: target)
            if result.isRefused {
                self = snapshot
                return result
            }
        }
        return .done(listingID: listingID)
    }

    @discardableResult
    mutating func repriceMarketListing(_ listingID: Int, unitPrice: Double) -> MarketActionResult {
        if serverListingID(forLocal: listingID) != nil { return .refused("Withdraw this listing and list it again to change its price.") }
        var result = MarketActionResult.done(listingID: listingID)
        update { s, d, _ in
            let catalog = MarketCatalog(state: s, data: d)
            var world = s.marketWorld
            guard let index = world.market.listingIndex(listingID) else { result = .refused(MarketError.listingNotFound.refusalText); return }
            var listing = world.market.listings[index]
            guard listing.seller == s.playerOwner else { result = .refused(MarketError.notTheSeller.refusalText); return }
            guard listing.kind == .equipmentOrVehicle || listing.kind == .buildingForSale || listing.kind == .plot || listing.kind.isRent else {
                result = .refused("The price of this listing cannot be changed. Withdraw it and list it again.")
                return
            }
            guard let base = s.marketBasePrice(of: listing, catalog: catalog) else { result = .refused(MarketError.noValue.refusalText); return }
            let reference = world.market.bandReference(for: listing, basePrice: base)
            let price = CentRounding.cents(unitPrice)
            guard price > 0, PriceBand.contains(price, reference: reference) else { result = .refused(MarketError.priceOutsideBand(reference: reference).refusalText); return }
            if listing.kind.isRent, !GuestRentRule(fairRent: base).accepts(price) { result = .refused(BuildRefusal.rentNobodyPays.message); return }
            listing.unitPrice = price
            world.market.listings[index] = listing
            s.marketWorld = world
        }
        return result
    }
}
