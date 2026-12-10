import XCTest
import GameCore
@testable import Finance
import PlayerMarket
@testable import Simulation

final class PlayerMarketBooksTests: XCTestCase {
    private let bread = MarketTestSupport.bread

    private func computerBuys(_ e: inout GameEngine, listingID: Int, quantity: Int?, buyer: String = "cp-NO-1") {
        e.update { s, d, _ in
            var world = s.marketWorld
            let catalog = MarketCatalog(state: s, data: d)
            let result = s.marketBuy(listingID: listingID, buyer: .player(buyer), quantity: quantity, buyerCountryCode: "NO", world: &world, catalog: catalog)
            XCTAssertTrue(result.isSuccess, "\(result)")
            s.marketWorld = world
        }
    }

    func testSellingGoodsBooksRevenueCostOfGoodsAndTheFee() throws {
        var e = try MarketTestSupport.engine()
        e.giveStock(bread, 100)
        let price = try XCTUnwrap(e.marketReference(good: bread, countryCode: "NO")).referencePrice
        let listing = try XCTUnwrap(e.listGoodsForSale(good: bread, quantity: 50, unitPrice: price).listingID)
        let before = e.state.books.year
        computerBuys(&e, listingID: listing, quantity: 30)
        let after = e.state.books.year
        let gross = CentRounding.cents(price * 30)
        XCTAssertEqual((after["rev"] ?? 0) - (before["rev"] ?? 0), gross, accuracy: 0.01)
        XCTAssertEqual((after["cogs"] ?? 0) - (before["cogs"] ?? 0), 30, accuracy: 0.01)
        XCTAssertEqual((after["oth"] ?? 0) - (before["oth"] ?? 0), SaleFee.onSale(of: gross), accuracy: 0.01)
        XCTAssertEqual(PeriodTotals.profit(after) - PeriodTotals.profit(before), gross - 30 - SaleFee.onSale(of: gross), accuracy: 0.02)
    }

    func testBuyingGoodsIsNotAnExpenseUntilTheyAreSold() throws {
        var e = try MarketTestSupport.engine()
        let offer = try XCTUnwrap(e.firstListing(of: bread, country: "SE"))
        let before = e.state.books.profit(.year)
        XCTAssertFalse(e.buyFromMarket(listingID: offer.id, quantity: 20).isRefused)
        XCTAssertEqual(e.state.books.profit(.year), before, accuracy: 0.01)
    }

    func testRentPaidAndRentReceivedAreBooked() throws {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        let offer = try XCTUnwrap(e.state.marketWorld.market.listings.first { $0.kind == .buildingForRent && $0.countryCode == "UK" })
        let before = e.state.books.year["rent"] ?? 0
        XCTAssertFalse(e.rentFromMarket(listingID: offer.id).isRefused)
        XCTAssertEqual((e.state.books.year["rent"] ?? 0) - before, offer.unitPrice, accuracy: 0.01)
    }

    func testTheIncomeTaxSeesAMarketProfit() throws {
        var e = try MarketTestSupport.engine()
        e.update { s, _, _ in s.addMarketStock(owner: s.playerOwner, good: bread, quantity: 100, unitCost: 0.01, countryCode: "NO") }
        let price = try XCTUnwrap(e.marketReference(good: bread, countryCode: "NO")).referencePrice
        let listing = try XCTUnwrap(e.listGoodsForSale(good: bread, quantity: 100, unitPrice: price).listingID)
        computerBuys(&e, listingID: listing, quantity: 100)
        var taxable = 0.0
        e.update { s, _, ctx in taxable = ProfitTax.assess(s, context: ctx).profit }
        XCTAssertGreaterThan(taxable, 0)
    }
}
