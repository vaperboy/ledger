import XCTest
import GameCore
import PlayerMarket
@testable import Simulation

final class PlayerMarketGoodsTakeDownTests: XCTestCase {
    func testWeeklyRunKeepsThePlayersOwnGoodsListings() throws {
        var e = try MarketTestSupport.engine(country: "NO", seed: 7)
        let flour = GoodID(rawValue: "flour")
        e.update { s, _, _ in s.addMarketStock(owner: s.playerOwner, good: flour, quantity: 100, unitCost: 8, countryCode: "NO") }
        let price = try XCTUnwrap(e.marketReference(good: flour, countryCode: "NO")).referencePrice
        let listing = try XCTUnwrap(e.listGoodsForSale(good: flour, quantity: 40, unitPrice: price, countryCode: "NO").listingID)
        XCTAssertEqual(e.marketSellableGoods().first { $0.good == flour }?.quantity, 60)
        XCTAssertTrue(e.myMarketListings().contains { $0.id == listing })
        e.update { s, d, _ in PlayerMarketWeek.run(&s, data: d) }
        XCTAssertNotNil(e.state.marketWorld.market.listing(listing))
        XCTAssertTrue(e.myMarketListings().contains { $0.id == listing })
    }
}
