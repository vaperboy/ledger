import Foundation
import GameCore
import Businesses
import PlayerMarket

extension GameState {
    func marketAssetValue(_ ref: AssetRef) -> Double {
        guard let record = holdings.record(ref) else { return 0 }
        switch ref.kind {
        case .equipment: return record.detail[MachineDetail.bookValue]?.double ?? 0
        case .vehicle: return record.detail["bv"]?.double ?? 0
        default: return record.detail[BuildingDetail.value]?.double ?? record.detail["val"]?.double ?? 0
        }
    }

    func marketBusinessValue(_ bundle: BusinessBundle, catalog: MarketCatalog, countryCode: String) -> Double {
        let floor = 1000 * catalog.costIndex(countryCode)
        let owner = (bundle.buildings + bundle.equipment + bundle.staffContracts).lazy.compactMap { holdings.record($0)?.usedBy }.first
        if let owner, let worth = CompanyPackage.worth(self, companyID: owner, data: catalog.data), worth.value > 0 { return max(CentRounding.cents(worth.value), floor) }
        let assets = (bundle.buildings + bundle.equipment).reduce(0) { $0 + marketAssetValue($1) }
        return max(assets, floor)
    }

    func marketBasePrice(kind: ListingKind, good: GoodID?, assets: [AssetRef], bundle: BusinessBundle?, countryCode: String, catalog: MarketCatalog) -> Double? {
        switch kind {
        case .goods:
            return good.flatMap { catalog.goodBase($0, countryCode: countryCode) }
        case .equipmentOrVehicle:
            return good.flatMap { catalog.modelBase($0.rawValue, countryCode: countryCode) }
        case .buildingForSale, .plot:
            let value = assets.first.map(marketAssetValue) ?? 0
            return value > 0 ? value : nil
        case .buildingForRent:
            let value = assets.first.map(marketAssetValue) ?? 0
            return value > 0 ? CentRounding.cents(value * MarketCatalog.fairRentShare) : nil
        case .plotForRent:
            guard let asset = assets.first, let use = plotUse(of: asset) else { return nil }
            let fair = plotFairRent(asset, use: use)
            return fair > 0 ? fair : nil
        case .wholeBusiness:
            return bundle.map { marketBusinessValue($0, catalog: catalog, countryCode: countryCode) }
        case .businessShare:
            guard let share = bundle?.share else { return nil }
            return CentRounding.cents(marketBusinessValue(businessBundle(share.companyID), catalog: catalog, countryCode: countryCode) * Double(share.percent) / 100)
        }
    }

    func marketBasePrice(of listing: Listing, catalog: MarketCatalog) -> Double? {
        marketBasePrice(kind: listing.kind, good: listing.good, assets: listing.assets, bundle: listing.bundle, countryCode: listing.countryCode, catalog: catalog)
    }

    func marketAgeYears(_ ref: AssetRef) -> Int {
        guard let year = holdings.record(ref)?.detail[MarketHoldingDetail.age]?.int, year > 0 else { return 0 }
        return max(0, GameCalendar.year(week: week) - year)
    }
}
