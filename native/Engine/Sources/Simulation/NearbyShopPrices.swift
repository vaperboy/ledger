import Foundation
import GameCore
import Businesses
import PlayerMarket

public struct ShopPrice: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var price: Double
}

public extension GameEngine {
    func nearbyShopPrices(companyID: Int, marketPrice: Double, limit: Int = 2) -> [ShopPrice] {
        guard let co = state.company(companyID), marketPrice > 0 else { return [] }
        return Competitors.members(state, for: co)
            .filter { !$0.isComputer && !$0.cheapEntrant }
            .sorted { ($0.strength, $1.companyName) > ($1.strength, $0.companyName) }
            .prefix(limit)
            .map { ShopPrice(id: $0.id, name: $0.companyName, price: CentRounding.cents(marketPrice * $0.priceFactor)) }
    }
}
