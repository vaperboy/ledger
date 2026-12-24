import Foundation
import GameCore
import Businesses
import ComputerPlayers
import PlayerMarket
import Property

extension GameState {
    func computerHoldings(_ profile: ComputerPlayerProfile, world: MarketWorld, catalog: MarketCatalog) -> (holdings: ComputerPlayerHoldings, assetReferences: [AssetRef: Double]) {
        let owner = profile.owner
        let code = profile.homeCountryCode
        var lots: [StockLot] = []
        var equipment: [OwnedEquipment] = []
        var buildings: [OwnedBuilding] = []
        var references: [AssetRef: Double] = [:]
        for record in holdings.held(by: owner) {
            let d = record.detail
            switch record.ref.kind {
            case .stockLot:
                lots.append(StockLot(good: GoodID(rawValue: d[MarketStockDetail.good]?.string ?? ""), quantity: Int(d[MarketStockDetail.quantity]?.double ?? 0), unitCost: d[MarketStockDetail.unitCost]?.double ?? 0))
            case .equipment, .vehicle:
                guard record.usedBy == nil, (d[MarketHoldingDetail.arrival]?.int ?? 0) <= marketToday, let key = d[MarketHoldingDetail.model]?.string, let base = catalog.modelBase(key, countryCode: code) else { continue }
                let reference = CentRounding.cents(world.market.referencePrice(countryCode: code, subject: .model(key), basePrice: base, ageYears: marketAgeYears(record.ref)))
                references[record.ref] = reference
                equipment.append(OwnedEquipment(asset: record.ref, value: reference))
            case .building:
                guard d[BuildingDetail.placeKind] != nil else { continue }
                let rent = CentRounding.cents((d[BuildingDetail.value]?.double ?? 0) * MarketCatalog.fairRentShare)
                references[record.ref] = rent
                buildings.append(OwnedBuilding(asset: record.ref, kind: BuildingKind(rawValue: d[BuildingDetail.placeKind]?.string ?? "") ?? .shop, estimatedMonthlyRent: rent,
                                               occupancy: lease(on: record.ref) == nil ? .empty : .leased))
            default:
                break
            }
        }
        var listedUnits: [GoodID: Int] = [:]
        let today = marketToday
        let listings = world.market.listings
        for index in listings.indices where listings[index].seller == owner && listings[index].kind == .goods && listings[index].countryCode == code && listings[index].isLive(on: today) {
            if let good = listings[index].good { listedUnits[good, default: 0] += listings[index].quantity }
        }
        if !listedUnits.isEmpty {
            lots = lots.compactMap { lot in
                let listed = listedUnits[lot.good] ?? 0
                guard listed > 0 else { return lot }
                let taken = min(listed, lot.quantity)
                listedUnits[lot.good] = listed - taken
                return lot.quantity > taken ? StockLot(good: lot.good, quantity: lot.quantity - taken, unitCost: lot.unitCost) : nil
            }
        }
        let myLeases = leases.filter { $0.landlord == owner && $0.tenant != playerOwner }
        let result = ComputerPlayerHoldings(cash: marketCash(of: owner, world: world), stockLots: lots, equipment: equipment, buildings: buildings, leases: myLeases,
                                            incoming: marketGoodsInTransit(to: owner, world: world))
        return (result, references)
    }

    func computerMarketView(countryCode: String, world: MarketWorld, catalog: MarketCatalog, assetReferences: [AssetRef: Double]) -> CountryMarketView {
        let today = marketToday
        let held = Set((serverGoodsMirror.places ?? [:]).values)
        let listings = world.market.listings.filter { listing in
            listing.countryCode == countryCode && listing.isLive(on: today) && !(listing.seller == playerOwner && (listing.kind == .plot || listing.kind == .buildingForSale) && held.contains(listing.id))
        }
        var infos: [GoodMarketInfo] = []
        for good in catalog.essentialGoods {
            guard let base = catalog.goodBase(good, countryCode: countryCode) else { continue }
            infos.append(GoodMarketInfo(good: good, referencePrice: CentRounding.cents(world.market.referencePrice(countryCode: countryCode, subject: .good(good), basePrice: base)),
                                        isEssential: true, weeklyDemand: catalog.weeklyDemand(good, countryCode: countryCode)))
        }
        var listingReferences: [Int: Double] = [:]
        for listing in listings where listing.kind != .goods {
            guard let base = marketBasePrice(of: listing, catalog: catalog) else { continue }
            listingReferences[listing.id] = world.market.bandReference(for: listing, basePrice: base)
        }
        return CountryMarketView(countryCode: countryCode, today: today, listings: listings, goods: infos, listingReferences: listingReferences, assetReferences: assetReferences)
    }
}
