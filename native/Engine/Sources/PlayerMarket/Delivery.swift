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
    public var forBusiness: Int? = nil
    public var exchangeRate: Double? = nil
}

public extension Delivery {
    init(buyer: OwnerRef, good: GoodID, quantity: Int, fromCountryCode: String, toCountryCode: String, unitCost: Double, arrivesOnDay: Int) {
        self.init(listingID: 0, buyer: buyer, fromCountryCode: fromCountryCode, toCountryCode: toCountryCode, good: good, quantity: quantity, assets: [],
                  shippingCost: 0, arrivesOnDay: arrivesOnDay, unitCost: unitCost)
    }
}
