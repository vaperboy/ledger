import GameCore

public struct StockLot: Codable, Sendable, Equatable {
    public var id: Int
    public var good: GoodID
    public var quantity: Double
    public var unitCost: Double
    public var owner: OwnerRef
    public var receivedWeek: Int

    public var assetRef: AssetRef { AssetRef(kind: .stockLot, id: id) }
    public var value: Double { quantity * unitCost }
}

public struct StockMovement: Codable, Sendable, Equatable {
    public var good: GoodID
    public var quantity: Double
    public var unitCost: Double

    public var value: Double { quantity * unitCost }
}
