import Foundation
import GameCore
import Countries
import Businesses

public struct TradeCrowding: Equatable, Sendable {
    public var open: Int
    public var room: Int
    public var share: Double
    public var cityName: String
    public var peoplePerBusiness: Int
}

public extension GameEngine {
    func tradeCrowding(tradeID: String, day: Int) -> TradeCrowding? {
        guard let row = tradeSupply(day: day, tradeIDs: [tradeID]).first else { return nil }
        return TradeCrowding(open: row.open, room: max(0, row.capacity - row.open), share: clamp(Double(row.open) / Double(max(1, row.capacity)), 0, 1),
                             cityName: row.cityName, peoplePerBusiness: row.peoplePerBusiness)
    }
}
