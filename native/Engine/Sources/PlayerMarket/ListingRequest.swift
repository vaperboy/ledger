import GameCore

public struct ListingRequest: Equatable, Sendable {
    public var seller: OwnerRef
    public var kind: ListingKind
    public var countryCode: String
    public var good: GoodID?
    public var assets: [AssetRef]
    public var quantity: Int
    public var unitPrice: Double
    public var leaseTermMonths: Int?
    public var bundle: BusinessBundle?
    public var ageYears: Int

    public init(seller: OwnerRef, kind: ListingKind, countryCode: String, good: GoodID? = nil, assets: [AssetRef] = [], quantity: Int = 1, unitPrice: Double, leaseTermMonths: Int? = nil, bundle: BusinessBundle? = nil, ageYears: Int = 0) {
        self.seller = seller
        self.kind = kind
        self.countryCode = countryCode
        self.good = good
        self.assets = assets
        self.quantity = quantity
        self.unitPrice = unitPrice
        self.leaseTermMonths = leaseTermMonths
        self.bundle = bundle
        self.ageYears = ageYears
    }
}
