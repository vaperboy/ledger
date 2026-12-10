import XCTest
import GameCore
@testable import Finance
import PlayerMarket
@testable import Simulation

enum MarketTestSupport {
    static let bread = GoodID(rawValue: "bread")
    static let cement = GoodID(rawValue: "cement")

    static func engine(country: String = "NO", seed: Int = 11, funds: Double = 500_000_000) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: seed, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, funds, why: "Test funds") }
        e.seedMarket()
        return e
    }

    static func world(_ e: GameEngine) -> MarketWorld { e.state.marketWorld }

    static func computerCash(_ world: MarketWorld) -> Double { world.computerCash.values.reduce(0, +) }

    static func sinks(_ world: MarketWorld) -> Double { world.feesPaid + world.shippingPaid + world.productionSpent }
}

extension GameEngine {
    mutating func seedMarket() {
        update { s, d, _ in PlayerMarketWeek.run(&s, data: d) }
    }

    mutating func giveStock(_ good: GoodID, _ quantity: Int, country: String = "NO") {
        update { s, _, _ in s.addMarketStock(owner: s.playerOwner, good: good, quantity: quantity, unitCost: 1, countryCode: country) }
    }

    func stock(_ good: GoodID, country: String = "NO") -> Int { state.marketStock(of: state.playerOwner, good: good, countryCode: country) }

    func cheapestGoodsListing(_ good: GoodID, country: String = "NO") -> MarketListingRow? {
        marketListings(kind: .goods, countryCode: country).first { $0.title == good.rawValue || $0.title.lowercased() == good.rawValue }
    }

    func firstListing(of good: GoodID, country: String) -> Listing? {
        state.marketWorld.market.listings.filter { $0.kind == .goods && $0.good == good && $0.countryCode == country && $0.seller != state.playerOwner }.sorted { $0.unitPrice < $1.unitPrice }.first
    }
}
