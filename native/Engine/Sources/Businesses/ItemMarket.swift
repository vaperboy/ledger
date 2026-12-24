import Foundation
import GameCore
import Production

public struct ItemMarketQuote: Codable, Equatable, Sendable {
    public var key: String
    public var price: Double
    public var base: Double
    public var buy: Double
    public var sell: Double
    public var rent: Double?
    public var change7d: Double
    public var forSale: Int
    public var wanted: Int
    public var estimated: Bool

    public init(key: String, price: Double, base: Double, buy: Double, sell: Double, rent: Double? = nil, change7d: Double = 0, forSale: Int = 0, wanted: Int = 0, estimated: Bool = true) {
        self.key = key; self.price = price; self.base = base; self.buy = buy; self.sell = sell; self.rent = rent
        self.change7d = change7d; self.forSale = forSale; self.wanted = wanted; self.estimated = estimated
    }
}

public struct ItemMarketBoard: Decodable, Sendable {
    public var country: String
    public var items: [ItemMarketQuote]
}

public enum ItemMarket {
    static let key = "mkp"
    static let luxuryPrefix = "lux:"
    static let factorRange = 0.5 ... 3.0

    public static func luxuryKey(_ itemID: String) -> String { luxuryPrefix + itemID }

    public static func apply(_ s: inout GameState, board: ItemMarketBoard) {
        var store = s.rest[key]?.object ?? [:]
        for quote in board.items where quote.price > 0 && quote.base > 0 {
            store[quote.key + "|" + board.country] = JSONValue(encoding: quote)
        }
        s.rest[key] = store.isEmpty ? nil : .object(store)
    }

    public static func quote(_ s: GameState, _ itemKey: String, countryCode: String) -> ItemMarketQuote? {
        s.rest[key]?[itemKey + "|" + countryCode].decoded(as: ItemMarketQuote.self)
    }

    public static func factor(_ s: GameState, _ itemKey: String, countryCode: String) -> Double {
        guard let quoted = quote(s, itemKey, countryCode: countryCode) else { return 1 }
        return min(factorRange.upperBound, max(factorRange.lowerBound, quoted.price / quoted.base))
    }
}
