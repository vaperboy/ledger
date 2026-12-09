import GameCore

public struct GoodsTransfer: Equatable, Codable, Sendable {
    public var good: GoodID
    public var quantity: Int
    public var countryCode: String
    public var from: OwnerRef
    public var to: OwnerRef
}

public struct AssetsTransfer: Equatable, Codable, Sendable {
    public var assets: [AssetRef]
    public var from: OwnerRef
    public var to: OwnerRef
}
