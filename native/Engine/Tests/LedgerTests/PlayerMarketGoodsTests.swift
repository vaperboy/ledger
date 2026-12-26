import XCTest
import GameCore
@testable import Finance
import PlayerMarket
import Businesses
@testable import Simulation

final class PlayerMarketGoodsTests: XCTestCase {
    private let bread = MarketTestSupport.bread

    func testListingNeedsStockAndAFairPrice() throws {
        var e = try MarketTestSupport.engine()
        XCTAssertEqual(e.listGoodsForSale(good: bread, quantity: 10, unitPrice: 1), .refused(MarketError.notEnoughStock.refusalText))
        e.giveStock(bread, 100)
        let reference = try XCTUnwrap(e.marketReference(good: bread, countryCode: "NO"))
        XCTAssertTrue(e.listGoodsForSale(good: bread, quantity: 10, unitPrice: reference.highestPrice * 1.5).isRefused)
        XCTAssertTrue(e.listGoodsForSale(good: bread, quantity: 10, unitPrice: reference.lowestPrice * 0.5).isRefused)
        XCTAssertTrue(e.listGoodsForSale(good: bread, quantity: 101, unitPrice: reference.referencePrice).isRefused)
        let result = e.listGoodsForSale(good: bread, quantity: 60, unitPrice: reference.referencePrice)
        XCTAssertNotNil(result.listingID)
        XCTAssertTrue(e.listGoodsForSale(good: bread, quantity: 50, unitPrice: reference.referencePrice).isRefused, "only 40 are left unlisted")
        XCTAssertEqual(e.myMarketListings().map(\.quantity), [60])
    }

    private func offerFromASeller(_ e: inout GameEngine, _ country: String) {
        let good = bread
        e.update { s, data, _ in
            var world = s.marketWorld
            let catalog = MarketCatalog(state: s, data: data)
            world.market.listings.removeAll { $0.kind == .goods && $0.good == good && $0.countryCode == country }
            let seller = OwnerRef.player("cp-" + country + "-1")
            s.addMarketStock(owner: seller, good: good, quantity: 500, unitCost: 1, countryCode: country)
            _ = s.marketList(ListingRequest(seller: seller, kind: .goods, countryCode: country, good: good, quantity: 500, unitPrice: catalog.goodBase(good, countryCode: country) ?? 1),
                             world: &world, catalog: catalog, countsListedGoods: false)
            s.marketWorld = world
        }
    }

    func testWithdrawAndRenew() throws {
        var e = try MarketTestSupport.engine()
        e.giveStock(bread, 100)
        let price = try XCTUnwrap(e.marketReference(good: bread, countryCode: "NO")).referencePrice
        let id = try XCTUnwrap(e.listGoodsForSale(good: bread, quantity: 10, unitPrice: price).listingID)
        for _ in 0..<3 { e.nextDay() }
        let before = try XCTUnwrap(e.myMarketListings().first).daysLeft
        XCTAssertFalse(e.renewMarketListing(id).isRefused)
        XCTAssertGreaterThan(try XCTUnwrap(e.myMarketListings().first).daysLeft, before)
        XCTAssertFalse(e.withdrawMarketListing(id).isRefused)
        XCTAssertTrue(e.myMarketListings().isEmpty)
        XCTAssertEqual(e.stock(bread), 100)
        XCTAssertTrue(e.withdrawMarketListing(id).isRefused)
    }

    func testBuyingPartOfAnOfferMovesMoneyAndDeliversNextDay() throws {
        var e = try MarketTestSupport.engine()
        offerFromASeller(&e, "NO")
        let offer = try XCTUnwrap(e.firstListing(of: bread, country: "NO"))
        let before = e.state.cash
        let sellerCash = MarketTestSupport.world(e).computerCash[offer.seller.computerID] ?? 0
        XCTAssertFalse(e.buyFromMarket(listingID: offer.id, quantity: 40).isRefused)
        let price = CentRounding.cents(offer.unitPrice * 40)
        XCTAssertEqual(e.state.cash, before - price, accuracy: 0.005)
        let world = MarketTestSupport.world(e)
        XCTAssertEqual(world.computerCash[offer.seller.computerID] ?? 0, sellerCash + price - SaleFee.onSale(of: price), accuracy: 0.005)
        XCTAssertEqual(world.market.listing(offer.id)?.quantity, offer.quantity - 40)
        XCTAssertEqual(e.stock(bread), 0, "not delivered yet")
        e.nextDay()
        XCTAssertEqual(e.stock(bread), 40)
    }

    func testBuyingAbroadCostsShippingAndTakesThreeToFiveDays() throws {
        var e = try MarketTestSupport.engine()
        offerFromASeller(&e, "SE")
        let offer = try XCTUnwrap(e.firstListing(of: bread, country: "SE"))
        let before = e.state.cash
        XCTAssertFalse(e.buyFromMarket(listingID: offer.id, quantity: 20).isRefused)
        let shipping = MarketTestSupport.world(e).shippingPaid
        XCTAssertGreaterThan(shipping, 0)
        XCTAssertEqual(e.state.cash, before - CentRounding.cents(offer.unitPrice * 20) - shipping, accuracy: 0.005)
        for _ in 0..<2 { e.nextDay() }
        XCTAssertEqual(e.stock(bread, country: "NO"), 0)
        for _ in 0..<3 { e.nextDay() }
        XCTAssertEqual(e.stock(bread, country: "NO"), 20)
    }

    func testBuyingWithoutMoneyAndBuyingYourOwnListingAreRefused() throws {
        var e = try MarketTestSupport.engine(funds: 0)
        e.update { s, _, _ in Ledger.set(&s, to: 5) }
        let offer = try XCTUnwrap(e.firstListing(of: bread, country: "NO"))
        XCTAssertTrue(e.buyFromMarket(listingID: offer.id, quantity: 500).isRefused)
        e.update { s, _, _ in Ledger.set(&s, to: 1_000_000) }
        e.giveStock(bread, 10)
        let price = try XCTUnwrap(e.marketReference(good: bread, countryCode: "NO")).referencePrice
        let own = try XCTUnwrap(e.listGoodsForSale(good: bread, quantity: 10, unitPrice: price).listingID)
        XCTAssertTrue(e.buyFromMarket(listingID: own).isRefused)
    }

    func testSellingToAnotherPlayerPaysThePriceMinusThreePercent() throws {
        var e = try MarketTestSupport.engine()
        e.giveStock(bread, 100)
        let price = try XCTUnwrap(e.marketReference(good: bread, countryCode: "NO")).referencePrice
        let id = try XCTUnwrap(e.listGoodsForSale(good: bread, quantity: 50, unitPrice: price).listingID)
        let before = e.state.cash
        let buyer = OwnerRef.player("cp-NO-1")
        e.update { s, d, _ in
            var world = s.marketWorld
            let catalog = MarketCatalog(state: s, data: d)
            XCTAssertTrue(s.marketBuy(listingID: id, buyer: buyer, quantity: 30, buyerCountryCode: "NO", world: &world, catalog: catalog).isSuccess)
            s.marketWorld = world
        }
        let total = CentRounding.cents(price * 30)
        XCTAssertEqual(e.state.cash, before + total - SaleFee.onSale(of: total), accuracy: 0.005)
        XCTAssertEqual(e.stock(bread), 50)
        XCTAssertEqual(e.state.heldListedRecords.reduce(0) { $0 + ($1.detail[MarketStockDetail.quantity]?.double ?? 0) }, 20)
        XCTAssertEqual(e.myMarketListings().first?.quantity, 20)
    }
}

final class PlayerMarketScopeTests: XCTestCase {
    func testTheWorldSizeIsChosenAtNewGame() throws {
        var none = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 11, computerPlayers: .none)
        var home = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 11, computerPlayers: .homeCountry)
        var full = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 11, computerPlayers: .full)
        for _ in 0..<7 { none.nextDay(); home.nextDay(); full.nextDay() }
        XCTAssertFalse(none.state.marketWorld.seeded)
        XCTAssertTrue(home.state.marketWorld.seeded)
        XCTAssertTrue(full.state.marketWorld.seeded)
        XCTAssertLessThan(home.computerPlayerCount, full.computerPlayerCount)
        XCTAssertEqual(none.computerPlayerCount, 0)
    }
}
