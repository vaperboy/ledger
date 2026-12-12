import Foundation
import Countries

public struct GameData: Sendable {
    public let countries: CountryBook
    public let catalog: TradeCatalog
    public let balance: Balance
    public var marketPurchasing: (any MarketPurchasing)?

    public init(countries: CountryBook, catalog: TradeCatalog, balance: Balance, marketPurchasing: (any MarketPurchasing)? = nil) {
        self.countries = countries
        self.catalog = catalog
        self.balance = balance
        self.marketPurchasing = marketPurchasing
    }

    public func withMarketPurchasing(_ purchasing: any MarketPurchasing) -> GameData {
        var copy = self
        copy.marketPurchasing = purchasing
        return copy
    }

    public static func bundled() throws -> GameData {
        GameData(countries: try CountryBook.bundled(), catalog: try TradeCatalog.bundled(), balance: try Balance.bundled())
    }
}
