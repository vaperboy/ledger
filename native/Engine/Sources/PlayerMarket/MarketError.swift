public enum MarketError: Error, Equatable, Sendable {
    case invalidListing(ListingProblem)
    case priceOutsideBand(reference: Double)
    case alreadyListed
    case alreadyLeased
    case tenantCannotList
    case listingNotFound
    case listingExpired
    case notTheSeller
    case buyerIsSeller
    case quantityUnavailable
    case insufficientFunds(needed: Double)
    case leaseNotFound
    case notALeaseParty
    case noticeAlreadyGiven
    case rentNotDue
    case evictionNotAllowed
    case leaseNotHeldBySeller
    case notOwned
    case assetNotIdle
    case notEnoughStock
    case securedAsset
    case inTransit
    case noValue
    case unknownModel
    case financing(String)
}

public enum ListingProblem: Equatable, Sendable {
    case nonPositivePrice
    case nonPositiveQuantity
    case missingGood
    case wrongAssets
    case missingBundle
    case missingLeaseTerm
}
