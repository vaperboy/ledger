import Foundation
import GameCore

public struct HeldLot: Codable, Equatable {
    public var id: Int
    public var detail: [String: JSONValue]

    public init(id: Int, detail: [String: JSONValue]) {
        self.id = id
        self.detail = detail
    }

    public var quantity: Double { detail[MarketStockDetail.quantity]?.double ?? 0 }
}

public struct ListedGoodsHold: Codable, Equatable {
    public var listingID: Int
    public var serverID: String?
    public var good: String
    public var countryCode: String
    public var lots: [HeldLot]

    public init(listingID: Int, serverID: String?, good: String, countryCode: String, lots: [HeldLot]) {
        self.listingID = listingID
        self.serverID = serverID
        self.good = good
        self.countryCode = countryCode
        self.lots = lots
    }

    public var quantity: Double { lots.reduce(0) { $0 + $1.quantity } }
}

extension GameState {
    public var listedGoodsHolds: [ListedGoodsHold] {
        get { rest[StateKey.listedGoods]?.decoded(as: [ListedGoodsHold].self) ?? [] }
        set {
            if newValue.isEmpty {
                rest.removeValue(forKey: StateKey.listedGoods)
            } else {
                rest[StateKey.listedGoods] = JSONValue(encoding: newValue)
            }
        }
    }

    public var heldListedRecords: [HoldingRecord] {
        listedGoodsHolds.flatMap(\.lots).map { HoldingRecord(ref: AssetRef(kind: .stockLot, id: $0.id), owner: playerOwner, detail: $0.detail) }
    }
}
