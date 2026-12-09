import GameCore

public enum ComputerPlayerAction: Equatable, Sendable {
    case listGoods(good: GoodID, quantity: Int, unitPrice: Double)
    case listEquipment(asset: AssetRef, unitPrice: Double)
    case listBuildingForRent(asset: AssetRef, monthlyRent: Double, termMonths: Int)
    case renewListing(listingID: Int)
    case withdrawListing(listingID: Int)
    case buyListing(listingID: Int, quantity: Int)
    case giveLeaseNotice(leaseID: Int)
    case evictTenant(leaseID: Int)
    case startProduction(output: GoodID, batches: Int)
    case setBusinessPrice(businessID: Int, unitPrice: Double)
}

public enum ComputerPlayerReason: String, Codable, Sendable {
    case offerOutsideBand
    case offerStale
    case offerNearingExpiry
    case essentialGoodMissingInCountry
    case essentialGoodOffer
    case stockForSale
    case surplusUndercut
    case restockBelowReference
    case restockInput
    case producedForStock
    case equipmentForSale
    case emptyBuildingToLet
    case evictionRightsReached
    case businessPriceDrift
    case premisesForBusiness
}

public struct PlannedAction: Equatable, Sendable {
    public var action: ComputerPlayerAction
    public var reason: ComputerPlayerReason

    public init(action: ComputerPlayerAction, reason: ComputerPlayerReason) {
        self.action = action
        self.reason = reason
    }
}
