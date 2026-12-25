import GameCore

public struct StockLot: Codable, Sendable, Equatable {
    public var id: Int
    public var good: GoodID
    public var quantity: Double
    public var unitCost: Double
    public var owner: OwnerRef
    public var receivedWeek: Int
    public var countryCode: String?
    public var businessID: Int?
    public var makerID: Int?

    public init(id: Int, good: GoodID, quantity: Double, unitCost: Double, owner: OwnerRef, receivedWeek: Int, countryCode: String? = nil, businessID: Int? = nil, makerID: Int? = nil) {
        self.id = id
        self.good = good
        self.quantity = quantity
        self.unitCost = unitCost
        self.owner = owner
        self.receivedWeek = receivedWeek
        self.countryCode = countryCode
        self.businessID = businessID
        self.makerID = makerID
    }

    public var assetRef: AssetRef { AssetRef(kind: .stockLot, id: id) }
    public var value: Double { quantity * unitCost }
}

public struct StockMovement: Codable, Sendable, Equatable {
    public var good: GoodID
    public var quantity: Double
    public var unitCost: Double

    public init(good: GoodID, quantity: Double, unitCost: Double) {
        self.good = good
        self.quantity = quantity
        self.unitCost = unitCost
    }

    public var value: Double { quantity * unitCost }
}
