import GameCore
import PlayerMarket

public enum DecisionViolationKind: Equatable, Sendable {
    case priceOutsideBand
    case unknownReference
    case sellsMoreThanHeld
    case sellsAssetNotHeld
    case assetListedTwice
    case buysOwnListing
    case buysUnknownListing
    case buysMoreThanListed
    case spendsMoreThanCash
    case touchesForeignListing
    case evictsWithoutRights
    case productionWithoutInputs
    case productionWithoutRecipe
}

public struct DecisionViolation: Equatable, Sendable {
    public var index: Int
    public var kind: DecisionViolationKind
}

public enum DecisionGuard {
    public static func violations(of actions: [PlannedAction], profile: ComputerPlayerProfile, holdings: ComputerPlayerHoldings, market: CountryMarketView, recipes: [ProducerRecipe] = []) -> [DecisionViolation] {
        var found: [DecisionViolation] = []
        var free: [GoodID: Int] = [:]
        for lot in holdings.stockLots { free[lot.good, default: 0] += lot.quantity }
        let ownedAssets = Set(holdings.equipment.map(\.asset) + holdings.buildings.map(\.asset))
        var listedAssets = Set(market.liveListings.filter { $0.seller == profile.owner }.flatMap(\.allAssets))
        var withdrawn: Set<Int> = []
        var bought: [Int: Int] = [:]
        var cash = holdings.cash

        func flag(_ index: Int, _ kind: DecisionViolationKind) { found.append(DecisionViolation(index: index, kind: kind)) }

        func checkBand(_ index: Int, price: Double, reference: Double?) {
            guard let reference else { return flag(index, .unknownReference) }
            if !PriceBand.contains(price, reference: reference) { flag(index, .priceOutsideBand) }
        }

        for (index, planned) in actions.enumerated() {
            switch planned.action {
            case .listGoods(let good, let quantity, let price):
                if quantity > (free[good] ?? 0) { flag(index, .sellsMoreThanHeld) }
                free[good, default: 0] -= quantity
                checkBand(index, price: price, reference: market.goods[good]?.referencePrice)
            case .listEquipment(let asset, let price):
                checkAsset(asset, index: index, owned: ownedAssets, listed: &listedAssets, flag: flag)
                checkBand(index, price: price, reference: market.reference(forAsset: asset, kind: .equipmentOrVehicle))
            case .listBuildingForRent(let asset, let rent, _):
                checkAsset(asset, index: index, owned: ownedAssets, listed: &listedAssets, flag: flag)
                checkBand(index, price: rent, reference: market.reference(forAsset: asset, kind: .buildingForRent))
            case .renewListing(let id):
                guard let listing = market.listing(id) else { flag(index, .touchesForeignListing); break }
                if listing.seller != profile.owner || withdrawn.contains(id) { flag(index, .touchesForeignListing) }
            case .withdrawListing(let id):
                guard let listing = market.listing(id), listing.seller == profile.owner else { flag(index, .touchesForeignListing); break }
                withdrawn.insert(id)
                listedAssets.subtract(listing.allAssets)
                if listing.kind == .goods, let good = listing.good { free[good, default: 0] += listing.quantity }
            case .buyListing(let id, let quantity):
                guard let listing = market.listing(id), listing.isLive(on: market.today) else { flag(index, .buysUnknownListing); break }
                if listing.seller == profile.owner { flag(index, .buysOwnListing) }
                bought[id, default: 0] += quantity
                if quantity <= 0 || bought[id, default: 0] > listing.quantity { flag(index, .buysMoreThanListed) }
                let cost = CentRounding.cents(listing.unitPrice * Double(quantity))
                if cost > cash + 1e-9 { flag(index, .spendsMoreThanCash) }
                cash -= cost
                checkBand(index, price: listing.unitPrice, reference: market.reference(for: listing))
            case .giveLeaseNotice(let id):
                if holdings.leases.first(where: { $0.id == id })?.side(of: profile.owner) == nil { flag(index, .touchesForeignListing) }
            case .evictTenant(let id):
                guard let lease = holdings.leases.first(where: { $0.id == id }), lease.landlord == profile.owner, lease.canBeEvicted else { flag(index, .evictsWithoutRights); break }
            case .startProduction(let output, let batches):
                guard let recipe = recipes.first(where: { $0.output == output }) else { flag(index, .productionWithoutRecipe); break }
                for input in recipe.inputs {
                    if (free[input.good] ?? 0) < input.quantity * batches { flag(index, .productionWithoutInputs) }
                    free[input.good, default: 0] -= input.quantity * batches
                }
                cash -= recipe.overheadCostPerBatch * Double(batches)
                if cash < -1e-9 { flag(index, .spendsMoreThanCash) }
            case .setBusinessPrice:
                break
            }
        }
        return found
    }

    private static func checkAsset(_ asset: AssetRef, index: Int, owned: Set<AssetRef>, listed: inout Set<AssetRef>, flag: (Int, DecisionViolationKind) -> Void) {
        if !owned.contains(asset) { flag(index, .sellsAssetNotHeld) }
        if !listed.insert(asset).inserted { flag(index, .assetListedTwice) }
    }
}
