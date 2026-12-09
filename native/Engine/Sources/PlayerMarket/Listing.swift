import GameCore

public struct Listing: Equatable, Codable, Sendable, Identifiable {
    public var id: Int
    public var seller: OwnerRef
    public var kind: ListingKind
    public var countryCode: String
    public var good: GoodID?
    public var assets: [AssetRef]
    public var quantity: Int
    public var unitPrice: Double
    public var listedOnDay: Int
    public var expiresOnDay: Int
    public var leaseTermMonths: Int?
    public var bundle: BusinessBundle?
    public var ageYears: Int = 0

    public var subject: ReferenceSubject {
        if kind == .goods, let good { return .good(good) }
        if kind == .equipmentOrVehicle, let good { return .model(good.rawValue) }
        return .kind(kind)
    }

    public var bandAssetCount: Int { kind == .equipmentOrVehicle ? max(1, assets.count) : 1 }

    public var perAssetPrice: Double { CentRounding.cents(unitPrice / Double(bandAssetCount)) }

    public var totalPrice: Double { CentRounding.cents(unitPrice * Double(quantity)) }

    public var allAssets: [AssetRef] { bundle?.movingAssets ?? assets }

    public func isLive(on day: Int) -> Bool { day < expiresOnDay && quantity > 0 }
}
