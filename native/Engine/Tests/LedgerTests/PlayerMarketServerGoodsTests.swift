import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
@testable import Simulation
@testable import SaveSystem

final class PlayerMarketServerGoodsTests: XCTestCase {
    private func listing(_ id: String, seller: String = "Paula78", mine: Bool = false, quantity: Int = 100, price: Double = 1, days: Int = 28) -> ServerGoodsListing {
        ServerGoodsListing(serverID: id, sellerName: seller, mine: mine, countryCode: "NO", good: "flour", quantity: quantity, unitPrice: price, daysLeft: days)
    }

    private func engine() throws -> GameEngine {
        var e = try ScenarioTests.engine("NO", seed: 21)
        _ = ScenarioTests.start(&e, "cafe", name: "Mirror Cafe")
        return e
    }

    func testServerGoodsShowUpAsMarketRowsFromTheirSeller() throws {
        var e = try engine()
        e.mirrorServerGoods([listing("a1"), listing("a2", seller: "Kari Nord", quantity: 20, price: 1.2)])
        let rows = e.marketListings(kind: .goods, countryCode: "NO").filter { $0.good?.rawValue == "flour" && $0.sellerName != ComputerLandlords.governmentImportsName }
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.map(\.sellerName).sorted(), ["Kari Nord", "Paula78"])
        XCTAssertFalse(rows.contains { $0.isMine })
        let id = try XCTUnwrap(e.localListingID(forServer: "a1"))
        XCTAssertEqual(e.serverListingID(forLocal: id), "a1")
        XCTAssertEqual(e.marketListingRow(id)?.quantity, 100)
        XCTAssertEqual(e.marketListingRow(id)?.daysLeft, 28)
    }

    func testAnotherPlayersListingKeepsItsRealDaysHoweverOftenYouPressNextDay() throws {
        var e = try engine()
        e.mirrorServerGoods([listing("a1", days: 2)])
        let id = try XCTUnwrap(e.localListingID(forServer: "a1"))
        for _ in 0..<9 {
            _ = e.nextDay()
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        }
        let row = try XCTUnwrap(e.marketListingRow(id))
        XCTAssertEqual(row.daysLeft, 2)
        XCTAssertEqual(row.realDaysLeft, 2)
    }

    func testTheOneGoodsMarketStepKeepsTheServerListingsItDoesNotRemove() throws {
        var e = try engine()
        let salmon = ServerGoodsListing(serverID: "keep", sellerName: "Kari Nord", mine: false, countryCode: "NO", good: "salmon", quantity: 10, unitPrice: 50, daysLeft: 9)
        e.mirrorServerGoods([listing("drop"), salmon])
        let kept = try XCTUnwrap(e.localListingID(forServer: "keep"))
        let dropped = try XCTUnwrap(e.localListingID(forServer: "drop"))
        e.approveServerAction(listingID: kept)
        e.approveServerAction(listingID: dropped)
        e.update { s, _, _ in
            var mirror = s.serverGoodsMirror
            mirror.appliedTrades = ["t1"]
            s.serverGoodsMirror = mirror
            var world = s.marketWorld
            world.computerCash["Paula78"] = 5
            s.marketWorld = world
        }
        let raw = JSONValue(encoding: e.state).object
        let after = try XCTUnwrap(JSONValue.object(StockLotMigration.apply(raw)).decoded(as: GameState.self))
        let mirror = after.serverGoodsMirror
        XCTAssertEqual(mirror.localIDs, ["keep": kept])
        XCTAssertEqual(mirror.approved, [kept])
        XCTAssertEqual(mirror.appliedTrades, ["t1"])
        XCTAssertEqual(mirror.shadowSellers, [])
        XCTAssertNil(after.marketWorld.computerCash["Paula78"])
        XCTAssertNotNil(after.marketWorld.market.listing(kept))
        XCTAssertNil(after.marketWorld.market.listing(dropped))
    }

    func testARefreshKeepsLocalIDsAndDropsWhatTheServerNoLongerHas() throws {
        var e = try engine()
        e.mirrorServerGoods([listing("a1"), listing("a2")])
        let first = try XCTUnwrap(e.localListingID(forServer: "a1"))
        e.mirrorServerGoods([listing("a1", quantity: 60, price: 1.1), listing("a3")])
        XCTAssertEqual(e.localListingID(forServer: "a1"), first)
        XCTAssertEqual(e.marketListingRow(first)?.quantity, 60)
        XCTAssertEqual(e.marketListingRow(first)?.unitPrice, 1.1)
        XCTAssertNil(e.localListingID(forServer: "a2"))
        XCTAssertNotNil(e.localListingID(forServer: "a3"))
        let ids = e.state.marketWorld.market.listings.map(\.id)
        XCTAssertEqual(ids, ids.sorted())
    }

    func testAMirroredListingCannotBeBoughtOrChangedWithoutTheServer() throws {
        var e = try engine()
        e.mirrorServerGoods([listing("a1")])
        let id = try XCTUnwrap(e.localListingID(forServer: "a1"))
        let cash = e.state.cash
        XCTAssertTrue(e.serverConfirmationNeeded(listingID: id))
        XCTAssertTrue(e.buyFromMarket(listingID: id, quantity: 5).isRefused)
        XCTAssertTrue(e.withdrawMarketListing(id).isRefused)
        XCTAssertTrue(e.renewMarketListing(id).isRefused)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertNil(try XCTUnwrap(e.marketBuyQuote(listingID: id, quantity: 5)).refusal)
        e.approveServerAction(listingID: id)
        XCTAssertFalse(e.serverConfirmationNeeded(listingID: id))
        XCTAssertEqual(e.buyFromMarket(listingID: id, quantity: 5), .done(listingID: id))
        XCTAssertTrue(e.serverConfirmationNeeded(listingID: id))
    }

    func testTheQuoteForAMirroredListingShowsLocalRulesOnly() throws {
        var e = try engine()
        e.mirrorServerGoods([listing("a1")])
        let id = try XCTUnwrap(e.localListingID(forServer: "a1"))
        let quote = try XCTUnwrap(e.marketBuyQuote(listingID: id, quantity: 40))
        XCTAssertNil(quote.refusal)
        XCTAssertEqual(quote.goodsPrice, 40, accuracy: 0.001)
        e.update { s, _, _ in Ledger.move(&s, -s.cash, why: "Spent") }
        XCTAssertNil(try XCTUnwrap(e.marketBuyQuote(listingID: id, quantity: 40)).refusal)
    }

    func testAServerPurchasePaysOnceAndTheGoodsArriveAfterTheTransit() throws {
        var e = try engine()
        let cashBefore = e.state.cash
        let good = GoodID(rawValue: "flour")
        let stockBefore = e.state.marketStockQuantity(of: e.state.playerOwner, good: good, countryCode: "NO")
        let purchase = ServerGoodsPurchase(tradeID: "t-1", good: "flour", quantity: 40, unitPrice: 1, total: 40, fromCountryCode: "NO", toCountryCode: "NO", transitDays: 1)
        XCTAssertTrue(e.bookServerPurchase(purchase))
        XCTAssertFalse(e.bookServerPurchase(purchase))
        XCTAssertTrue(e.serverPurchaseBooked("t-1"))
        XCTAssertEqual(e.state.cash, cashBefore, accuracy: 0.01)
        XCTAssertEqual(e.state.marketStockQuantity(of: e.state.playerOwner, good: good, countryCode: "NO"), stockBefore, accuracy: 0.001)
        XCTAssertEqual(e.state.marketWorld.deliveries.count, 1)
        XCTAssertEqual(e.state.marketWorld.deliveries.first?.arrivesOnDay, e.state.marketToday + 1)
        let now = ServerGoodsPurchase(tradeID: "t-2", good: "flour", quantity: 10, unitPrice: 1, total: 10, fromCountryCode: "NO", toCountryCode: "NO", transitDays: 0)
        XCTAssertTrue(e.bookServerPurchase(now))
        XCTAssertEqual(e.state.marketStockQuantity(of: e.state.playerOwner, good: good, countryCode: "NO"), stockBefore + 10, accuracy: 0.001)
    }

    func testTheServerCashCorrectionMovesThePhoneCashByTheDifference() throws {
        var e = try engine()
        let before = e.state.cash
        e.adoptServerCash(-250)
        XCTAssertEqual(e.state.cash, before - 250, accuracy: 0.001)
        e.adoptServerCash(1_000)
        XCTAssertEqual(e.state.cash, before + 750, accuracy: 0.001)
        e.adoptServerCash(0)
        e.adoptServerCash(.nan)
        XCTAssertEqual(e.state.cash, before + 750, accuracy: 0.001)
    }

    func testThePurchaseNoteFromTheServerBooksTheSameTradeOnlyOnce() throws {
        var e = try engine()
        let cashBefore = e.state.cash
        let meta: JSONValue = .object(["tradeID": .string("t-9"), "kind": .string("goods"), "good": .string("flour"), "quantity": .number(30), "unitPrice": .number(1), "price": .number(30),
                                       "fromCountryCode": .string("NO"), "toCountryCode": .string("NO"), "transitDays": .number(0)])
        let note = OnlineSettlement(id: "n-1", amount: 0, currency: "NOK", kind: "pm_purchase", label: "You bought", meta: meta)
        e.bookOnlineSettlements([note])
        XCTAssertEqual(e.state.cash, cashBefore, accuracy: 0.01)
        XCTAssertTrue(e.serverPurchaseBooked("t-9"))
        e.bookOnlineSettlements([OnlineSettlement(id: "n-2", amount: 0, currency: "NOK", kind: "pm_purchase", label: "You bought", meta: meta)])
        XCTAssertEqual(e.state.cash, cashBefore, accuracy: 0.01)
    }

    func testTheServerAlreadyCheckedThePriceBandSoALocalReferenceDoesNotRefuseTheBuy() throws {
        var e = try engine()
        e.mirrorServerGoods([listing("far", price: 5)])
        let id = try XCTUnwrap(e.localListingID(forServer: "far"))
        XCTAssertNil(try XCTUnwrap(e.marketBuyQuote(listingID: id, quantity: 1)).refusal)
        let own = e.listGoodsForSale(good: GoodID(rawValue: "flour"), quantity: 1, unitPrice: 5, countryCode: "NO")
        XCTAssertTrue(own.isRefused)
    }

    func testMirroringLeavesNoShadowStockBehind() throws {
        var e = try engine()
        let lotsBefore = e.state.holdings.records.filter { $0.ref.kind == .stockLot }.count
        e.mirrorServerGoods([listing("a1"), listing("a2", seller: "Kari Nord")])
        XCTAssertGreaterThan(e.state.holdings.records.filter { $0.ref.kind == .stockLot }.count, lotsBefore)
        XCTAssertTrue(e.accountHoldings().filter { $0.kind != ServerValuationRules.recordKind }.allSatisfy { holding in e.state.holdings.record(AssetRef(kind: AssetKind(rawValue: holding.kind) ?? .plot, id: holding.id))?.owner == e.state.playerOwner })
        e.clearServerGoodsMirror()
        XCTAssertEqual(e.state.holdings.records.filter { $0.ref.kind == .stockLot }.count, lotsBefore)
        XCTAssertFalse(e.state.marketWorld.market.listings.contains { $0.seller == .player("Paula78") || $0.seller == .player("Kari Nord") })
        XCTAssertNil(e.state.rest[StateKey.playerMarketServer])
        XCTAssertNil(e.state.marketWorld.computerCash["Paula78"])
    }

    func testMyOwnServerGoodsListingIsTakenDownAndTheStockStaysWithMe() throws {
        var e = try engine()
        let flour = GoodID(rawValue: "flour")
        e.update { s, _, _ in s.addMarketStock(owner: s.playerOwner, good: flour, quantity: 50, unitCost: 8, countryCode: "NO") }
        let held = e.state.marketStockQuantity(of: e.state.playerOwner, good: flour, countryCode: "NO")
        let localID = try XCTUnwrap(e.listGoodsForSale(good: flour, quantity: 20, unitPrice: 11, countryCode: "NO").listingID)
        e.attachServerListing(localID: localID, serverID: "mine-1")
        e.mirrorServerGoods([listing("mine-1", seller: "T", mine: true, quantity: 20, price: 11)])
        XCTAssertNil(e.localListingID(forServer: "mine-1"))
        XCTAssertFalse(e.myMarketListings().contains { $0.kind == .goods })
        XCTAssertEqual(e.state.marketStockQuantity(of: e.state.playerOwner, good: flour, countryCode: "NO"), held - 20, accuracy: 0.001)
        XCTAssertEqual(e.listedGoodsRows.map(\.quantity), [20])
    }

    func testASaleSettlementPaysTheNetAmountAndTakesTheGoodsOnce() throws {
        var e = try engine()
        e.update { s, _, _ in s.addMarketStock(owner: s.playerOwner, good: GoodID(rawValue: "flour"), quantity: 50, unitCost: 8, countryCode: "NO") }
        let cashBefore = e.state.cash
        let stockBefore = e.state.marketStockQuantity(of: e.state.playerOwner, good: GoodID(rawValue: "flour"), countryCode: "NO")
        let sale = OnlineSettlement(id: "s-1", amount: 388, currency: "NOK", kind: "pm_sale", label: "Kari bought from you",
                                    meta: .object(["good": .string("flour"), "quantity": .number(40), "countryCode": .string("NO"), "gross": .number(400), "fee": .number(12)]))
        XCTAssertEqual(e.bookOnlineSettlements([sale]), ["s-1"])
        let rate = OnlineSettlements.rate("NOK", e.state, e.data)
        XCTAssertEqual(e.state.cash, cashBefore + 388 * rate, accuracy: 0.01)
        XCTAssertEqual(e.state.marketStockQuantity(of: e.state.playerOwner, good: GoodID(rawValue: "flour"), countryCode: "NO"), stockBefore - 40, accuracy: 0.001)
        XCTAssertEqual(e.bookOnlineSettlements([sale]), ["s-1"])
        XCTAssertEqual(e.state.marketStockQuantity(of: e.state.playerOwner, good: GoodID(rawValue: "flour"), countryCode: "NO"), stockBefore - 40, accuracy: 0.001)
        XCTAssertEqual(e.state.cash, cashBefore + 388 * rate, accuracy: 0.01)
    }

    func testPurchaseAndExpiryNotesMoveNothing() throws {
        var e = try engine()
        let cash = e.state.cash
        let notes = [OnlineSettlement(id: "p-1", amount: 0, currency: "NOK", kind: "pm_purchase", label: "You bought", meta: .object(["good": .string("flour"), "quantity": .number(5)])),
                     OnlineSettlement(id: "x-1", amount: 0, currency: "NOK", kind: "pm_listing_expired", label: "Expired")]
        XCTAssertEqual(e.bookOnlineSettlements(notes), ["p-1", "x-1"])
        XCTAssertEqual(e.state.cash, cash)
    }
}
