import Foundation
import GameCore
import Businesses
import Production
import PlayerMarket

public enum SellerKind: Equatable, Sendable {
    case you, player, government
}

public struct MarketListingRow: Equatable, Sendable, Identifiable {
    public var id: Int
    public var kind: ListingKind
    public var countryCode: String
    public var title: String
    public var isMine: Bool
    public var sellerName: String
    public var sellerKind: SellerKind
    public var quantity: Int
    public var unitPrice: Double
    public var totalPrice: Double
    public var referencePrice: Double
    public var lowestPrice: Double
    public var highestPrice: Double
    public var daysLeft: Int
    public var leaseTermMonths: Int?
    public var ageYears: Int
    public var good: GoodID?
    public var unitName: String
    public var assets: [AssetRef]
    public var deliveryDays: Int
    public var shippingPerUnit: Double
    public var businessCompanyID: Int?
    public var sharePercent: Int?
    public var groupIDs: [Int] = []
    public var isShopStock = false
    public var realDaysLeft: Int? = nil

    public var buyableCount: Int { isShopStock ? GovernmentMachineShop.maxPerOrder : max(1, groupIDs.count) }

    public var band: MarketReferenceBand { MarketReferenceBand(referencePrice: referencePrice, lowestPrice: lowestPrice, highestPrice: highestPrice, fromTrades: true) }
}

public struct MarketReferenceBand: Equatable, Sendable {
    public var referencePrice: Double
    public var lowestPrice: Double
    public var highestPrice: Double
    public var fromTrades: Bool
}

public extension GameEngine {
    func marketListings(kind: ListingKind, countryCode: String? = nil) -> [MarketListingRow] {
        guard !kind.isRent else { return [] }
        let rows: [MarketListingRow] = readMemo.value(stateStamp, "marketListings|\(kind)|\(countryCode ?? "-")") { localListingRows(kind: kind, countryCode: countryCode) }
        return MarketListingGrouping.group(rows + remoteBusinessRows(kind: kind, countryCode: countryCode))
    }

    private func localListingRows(kind: ListingKind, countryCode: String?) -> [MarketListingRow] {
        let catalog = MarketCatalog(state: state, data: data)
        let world = state.marketWorld
        let today = state.marketToday
        let logistics = state.buyerLogistics(state.playerOwner, countryCode: state.homeCountryCode, catalog: catalog)
        return world.market.listings
            .filter { $0.kind == kind && $0.isLive(on: today) && (countryCode == nil || $0.countryCode == countryCode) }
            .compactMap { state.marketRow($0, world: world, catalog: catalog, logistics: logistics) }
            .sorted { (sellerRank($0, world), $0.unitPrice, $0.id) < (sellerRank($1, world), $1.unitPrice, $1.id) }
    }

    private func sellerRank(_ row: MarketListingRow, _ world: MarketWorld) -> Int {
        if row.sellerKind == .government { return 2 }
        return world.market.listing(row.id).map { ComputerLandlords.isComputerPlayer($0.seller) } == true ? 1 : 0
    }

    func myMarketListings() -> [MarketListingRow] {
        let catalog = MarketCatalog(state: state, data: data)
        let world = state.marketWorld
        let today = state.marketToday
        let logistics = state.buyerLogistics(state.playerOwner, countryCode: state.homeCountryCode, catalog: catalog)
        return world.market.listings
            .filter { $0.seller == state.playerOwner && !$0.kind.isRent && $0.isLive(on: today) }
            .compactMap { state.marketRow($0, world: world, catalog: catalog, logistics: logistics) }
            .sorted { $0.id < $1.id }
    }

    func myPlaceListings() -> [MarketListingRow] {
        let catalog = MarketCatalog(state: state, data: data)
        let world = state.marketWorld
        let today = state.marketToday
        let logistics = state.buyerLogistics(state.playerOwner, countryCode: state.homeCountryCode, catalog: catalog)
        return world.market.listings
            .filter { $0.seller == state.playerOwner && $0.kind.isRent && $0.isLive(on: today) }
            .compactMap { state.marketRow($0, world: world, catalog: catalog, logistics: logistics) }
            .sorted { $0.id < $1.id }
    }

    func marketReference(good: GoodID, countryCode: String) -> MarketReferenceBand? {
        guard let base = MarketCatalog(state: state, data: data).goodBase(good, countryCode: countryCode) else { return nil }
        return state.referenceBand(.good(good), countryCode: countryCode, base: base, ageYears: 0)
    }

    func marketReference(machineModel: String, ageYears: Int, countryCode: String) -> MarketReferenceBand? {
        guard let base = MarketCatalog(state: state, data: data).modelBase(machineModel, countryCode: countryCode) else { return nil }
        return state.referenceBand(.model(machineModel), countryCode: countryCode, base: base, ageYears: ageYears)
    }

    func marketReference(asset: AssetRef, rent: Bool = false) -> MarketReferenceBand? {
        let value = state.marketAssetValue(asset)
        guard value > 0 else { return nil }
        let base = rent ? state.fairRent(building: asset) : value
        guard base > 0 else { return nil }
        return MarketReferenceBand(referencePrice: base, lowestPrice: base * PriceBand.lowerFactor, highestPrice: base * PriceBand.upperFactor, fromTrades: false)
    }

    var computerPlayerCount: Int { Set(state.holdings.records.compactMap { record -> String? in
        if case .player(let id) = record.owner, id.hasPrefix("cp-") { return id }
        return nil
    }).count }

    func computerLeaderboardRows(countryCode: String? = nil) -> [LeaderboardSubmission] {
        let world = state.marketWorld
        return world.computerCash.keys.sorted().compactMap { id -> LeaderboardSubmission? in
            let owner = OwnerRef.player(id)
            guard ComputerLandlords.isComputerPlayer(owner), owner != MarketFiller.owner else { return nil }
            if let countryCode, id.split(separator: "-").dropFirst().first.map(String.init) != countryCode { return nil }
            let assets = state.holdings.assetValue(of: owner) { record in
                record.ref.kind == .stockLot ? record.detail[MarketStockDetail.value]?.double ?? 0 : state.marketAssetValue(record.ref)
            }
            return LeaderboardSubmission(playerID: id, name: ComputerLandlords.displayName(owner, countries: data.countries), week: state.week,
                                         netWorth: CentRounding.cents((world.computerCash[id] ?? 0) + assets), tradingResult: 0)
        }
    }
}

extension GameState {
    func referenceBand(_ subject: ReferenceSubject, countryCode: String, base: Double, ageYears: Int) -> MarketReferenceBand {
        let world = marketWorld
        let reference = CentRounding.cents(world.market.referencePrice(countryCode: countryCode, subject: subject, basePrice: base, ageYears: ageYears))
        let recent = world.market.trades.filter { $0.countryCode == countryCode && $0.subject == subject }.count
        return MarketReferenceBand(referencePrice: reference, lowestPrice: reference * PriceBand.lowerFactor, highestPrice: reference * PriceBand.upperFactor, fromTrades: recent >= ReferencePrice.minimumTrades)
    }

    func marketRow(_ listing: Listing, world: MarketWorld, catalog: MarketCatalog, logistics: BuyerLogistics) -> MarketListingRow? {
        guard let base = marketBasePrice(of: listing, catalog: catalog) else { return nil }
        let reference = world.market.bandReference(for: listing, basePrice: base)
        let range = PriceBand.range(reference: reference)
        let quote = DeliveryPlanner.quote(kind: listing.kind, units: 1, fromCountryCode: listing.countryCode, toCountryCode: homeCountryCode,
                                          distance: catalog.regions.distance(from: listing.countryCode, to: homeCountryCode), logistics: logistics, tariff: catalog.tariff, good: listing.good, unitPrice: listing.unitPrice)
        return MarketListingRow(id: listing.id, kind: listing.kind, countryCode: listing.countryCode, title: marketTitle(listing, world: world, catalog: catalog), isMine: listing.seller == playerOwner,
                                sellerName: listing.kind == .goods && ComputerLandlords.isComputerPlayer(listing.seller)
                                    ? ComputerLandlords.supplierName(listing.seller, good: listing.good, countries: catalog.data.countries)
                                    : marketSellerName(listing.seller, role: listing.kind.governmentRole, catalog: catalog),
                                sellerKind: listing.kind == .goods && ComputerLandlords.isWholesaler(listing.seller) ? .player : sellerKind(listing.seller), quantity: listing.quantity, unitPrice: listing.unitPrice, totalPrice: listing.totalPrice,
                                referencePrice: reference, lowestPrice: range.lowerBound, highestPrice: range.upperBound, daysLeft: serverGoodsMirror.realDaysLeft?[String(listing.id)] ?? max(0, listing.expiresOnDay - marketToday),
                                leaseTermMonths: listing.leaseTermMonths, ageYears: listing.ageYears,
                                good: listing.good, unitName: listing.kind == .goods ? listing.good.flatMap { catalog.production.good($0) }.map { $0.unit.marketName } ?? "" : "",
                                assets: listing.assets, deliveryDays: quote?.days ?? 0, shippingPerUnit: quote?.shippingCost ?? 0, businessCompanyID: world.businessListings[listing.id] ?? listing.bundle?.share?.companyID, sharePercent: listing.bundle?.share?.percent,
                                groupIDs: [listing.id], isShopStock: listing.kind == .equipmentOrVehicle && listing.seller == MarketFiller.owner, realDaysLeft: serverGoodsMirror.realDaysLeft?[String(listing.id)])
    }

    func marketTitle(_ listing: Listing, world: MarketWorld, catalog: MarketCatalog) -> String {
        switch listing.kind {
        case .goods: return listing.good.flatMap { catalog.production.good($0)?.name } ?? "Goods"
        case .equipmentOrVehicle: return listing.good.map { catalog.modelName($0.rawValue) } ?? "Machine"
        case .buildingForSale, .buildingForRent, .plot, .plotForRent:
            return listing.assets.first.flatMap { holdings.record($0) }.map(marketPropertyTitle) ?? "Property"
        case .wholeBusiness:
            return world.businessListings[listing.id].flatMap { company($0)?.name } ?? "A business"
        case .businessShare:
            guard let share = listing.bundle?.share else { return "A share of a business" }
            return "\(share.percent)% of \(company(share.companyID)?.name ?? "a business")"
        }
    }

    func marketSellerName(_ owner: OwnerRef, role: ComputerLandlords.GovernmentRole, catalog: MarketCatalog) -> String {
        if owner == playerOwner { return player.name }
        return ComputerLandlords.shownName(owner, role: role, countries: catalog.data.countries)
    }

    func sellerKind(_ owner: OwnerRef) -> SellerKind {
        if owner == playerOwner { return .you }
        return ComputerLandlords.isComputerPlayer(owner) ? .government : .player
    }
}

extension ListingKind {
    var governmentRole: ComputerLandlords.GovernmentRole {
        switch self {
        case .goods, .equipmentOrVehicle: return .imports
        case .buildingForSale, .buildingForRent, .plot, .plotForRent, .wholeBusiness, .businessShare: return .land
        }
    }
}


extension GoodUnit {
    var marketName: String {
        switch self {
        case .kilogram: return "kg"
        case .tonne: return "t"
        case .litre: return "l"
        case .cubicMetre: return "m3"
        case .metre: return "m"
        case .piece: return "pcs"
        case .buildUnit: return "units"
        case .hour: return "h"
        case .megawattHour: return "MWh"
        }
    }
}

extension GameState {
    func marketPropertyTitle(_ record: HoldingRecord) -> String {
        if let space = companySpace(record.ref) { return space.property.name }
        if let title = record.detail[BuildingDetail.title]?.string, !title.isEmpty { return title }
        if let building = building(record) { return "\(building.kind.rawValue.capitalized) in \(building.plot.district)" }
        if let plot = plot(record) { return "Plot in \(plot.district)" }
        return "Property"
    }
}
