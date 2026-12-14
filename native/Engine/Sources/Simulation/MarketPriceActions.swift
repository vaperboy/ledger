import Foundation
import GameCore
import Businesses

public extension GameEngine {
    func marketPrice(tradeID: String, itemID: String? = nil, countryCode: String? = nil) -> Double? {
        MarketPrices.price(state, data: data, trade: tradeID, item: itemID, country: countryCode)
    }

    mutating func setOutsideSuppliers(countryCode: String, players: Int, companies: [String: Int]) {
        update { s, _, _ in MarketPrices.setOutside(&s, country: countryCode, players: players, companies: companies) }
    }
}
