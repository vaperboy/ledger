import Foundation
import GameCore
import Businesses
import PlayerMarket

extension GameState {
    mutating func stockGovernmentMachineShopOnSideIDs(world: inout MarketWorld, catalog: MarketCatalog) {
        let mainNext = nextID
        let leaseNext = world.market.nextLeaseID
        nextID = rest["shopID"]?.int ?? 1_000_000_000
        stockGovernmentMachineShop(for: companies.filter { $0.status == .setup || $0.status == .open }, world: &world, catalog: catalog)
        rest["shopID"] = .number(Double(nextID))
        nextID = mainNext
        world.market.nextLeaseID = leaseNext
    }

    mutating func stockGovernmentMachineShop(for shoppers: [Company], world: inout MarketWorld, catalog: MarketCatalog) {
        let today = marketToday
        var offered = Set<String>()
        var listedAssets = Set<AssetRef>()
        for listing in world.market.listings {
            listedAssets.formUnion(listing.allAssets)
            if listing.kind == .equipmentOrVehicle, listing.seller == MarketFiller.owner, listing.isLive(on: today), let good = listing.good { offered.insert(listing.countryCode + "|" + good.rawValue) }
        }
        var shelf: [String: [AssetRef]] = [:]
        for record in holdings.held(by: MarketFiller.owner, kind: .equipment) + holdings.held(by: MarketFiller.owner, kind: .vehicle) where !listedAssets.contains(record.ref) {
            guard let key = record.detail[MarketHoldingDetail.model]?.string, record.detail["src"]?.string != "used" else { continue }
            shelf[key, default: []].append(record.ref)
        }
        for company in shoppers {
            guard let trade = catalog.data.catalog[company.type] else { continue }
            for spec in trade.equipment where spec.cost > 0 && spec.id != "fit" {
                let keys = spec.vehicleModels.map { $0.map { ModelKey.vehicle(modelID: $0) } } ?? [ModelKey.equipment(trade: trade.id, equipmentID: spec.id)]
                for key in keys where !offered.contains(company.countryCode + "|" + key) {
                    guard let base = catalog.modelBase(key, countryCode: company.countryCode) else { continue }
                    let unit = CentRounding.cents(world.market.referencePrice(countryCode: company.countryCode, subject: .model(key), basePrice: base, ageYears: 0))
                    let reused = shelf[key]?.popLast()
                    let ref = reused ?? addMakerMachine(spec: spec, key: key, unitPrice: unit, company: company, data: catalog.data)
                    let request = ListingRequest(seller: MarketFiller.owner, kind: .equipmentOrVehicle, countryCode: company.countryCode, assets: [ref], unitPrice: unit)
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
}

public extension GameEngine {
    mutating func stockGovernmentMachineShop() {
        update { s, d, _ in s.stockGovernmentMachineShopForPlayer(data: d) }
    }
}
