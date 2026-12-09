import GameCore

public struct VentureAsset: Equatable, Codable, Sendable {
    public var ref: AssetRef
    public var bookValue: Double
    public var businessID: Int?

    public init(ref: AssetRef, bookValue: Double, businessID: Int? = nil) {
        self.ref = ref
        self.bookValue = bookValue
        self.businessID = businessID
    }
}

public struct VentureBusiness: Equatable, Codable, Sendable {
    public var id: Int
    public var assets: [VentureAsset]

    public init(id: Int, assets: [VentureAsset]) {
        self.id = id
        self.assets = assets
    }

    public var bookValue: Double { assets.reduce(0) { $0 + $1.bookValue } }
}
