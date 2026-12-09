import GameCore

public struct Delivery: Equatable, Codable, Sendable {
    public var listingID: Int
    public var buyer: OwnerRef
    public var fromCountryCode: String
    public var toCountryCode: String
    public var good: GoodID?
    public var quantity: Int
    public var assets: [AssetRef]
    public var shippingCost: Double
    public var arrivesOnDay: Int
    public var unitCost: Double = 0
}
