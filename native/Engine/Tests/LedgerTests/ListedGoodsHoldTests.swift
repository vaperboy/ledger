import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class ListedGoodsHoldTests: XCTestCase {
    private let flour = GoodID(rawValue: "flour")

    private func engine() throws -> GameEngine {
        var e = try ScenarioTests.engine("NO", seed: 21)
        _ = ScenarioTests.start(&e, "cafe", name: "Hold Cafe")
        let flour = self.flour
        e.update { s, _, _ in
            _ = s.takeMarketGoods(owner: s.playerOwner, good: flour, quantity: 1_000_000, countryCode: "NO")
            s.addMarketStock(owner: s.playerOwner, good: flour, quantity: 50, unitCost: 8, countryCode: "NO")
        }
        return e
    }

    private func price(_ e: GameEngine) -> Double { e.marketReference(good: flour, countryCode: "NO")?.referencePrice ?? 0 }

    private func free(_ e: GameEngine) -> Double { e.state.marketStockQuantity(of: e.state.playerOwner, good: flour, countryCode: "NO") }

    private func reported(_ e: GameEngine) -> Int {
        e.accountHoldings().filter { $0.kind == "stockLot" && $0.good == "flour" }.reduce(0) { $0 + ($1.quantity ?? 0) }
    }

    private func sellAllAtHome(_ e: inout GameEngine) {
        let flour = self.flour
        e.update { s, d, _ in _ = s.sellOnMarket(good: flour, quantity: 1_000, countryCode: "NO", data: d) }
        e.update { s, _, _ in _ = s.consumeStock(good: flour, quantity: 1_000, countryCode: "NO") }
    }

    private func listed(_ e: inout GameEngine, quantity: Int = 40) throws -> Int {
        let id = try XCTUnwrap(e.listGoodsForSale(good: flour, quantity: quantity, unitPrice: price(e), countryCode: "NO").listingID)
        e.attachServerListing(localID: id, serverID: "mine-1")
        return id
    }

    private func sale(_ units: Int) -> OnlineSettlement {
        OnlineSettlement(id: "s-\(units)", amount: 100, currency: "NOK", kind: "pm_sale", label: "Kari bought from you",
                         meta: .object(["listingID": .string("mine-1"), "good": .string("flour"), "quantity": .number(Double(units)), "countryCode": .string("NO")]))
    }

    func testListedGoodsCannotBeSoldOrUsedAtHome() throws {
        var e = try engine()
        _ = try listed(&e)
        sellAllAtHome(&e)
        XCTAssertEqual(reported(e), 40)
    }

    func testListingKeepsTheSameNetWorthAndReportsEveryUnit() throws {
        var e = try engine()
        let worth = Valuation.netWorth(e.state, trades: e.data.catalog).total
        _ = try listed(&e)
        XCTAssertEqual(Valuation.netWorth(e.state, trades: e.data.catalog).total, worth, accuracy: 0.01)
        XCTAssertEqual(reported(e), 50)
    }

    func testASaleTakesTheHeldUnitsAndTheRestStayHeld() throws {
        var e = try engine()
        _ = try listed(&e)
        XCTAssertEqual(e.bookOnlineSettlements([sale(15)]), ["s-15"])
        XCTAssertEqual(reported(e), 35)
        XCTAssertEqual(free(e), 10, accuracy: 0.001)
    }

    func testAnEndedServerListingGivesTheGoodsBack() throws {
        var e = try engine()
        _ = try listed(&e)
        let note = OnlineSettlement(id: "x-1", amount: 0, currency: "NOK", kind: "pm_listing_expired", label: "Your listing expired.",
                                    meta: .object(["listingID": .string("mine-1"), "good": .string("flour"), "quantity": .number(40)]))
        _ = e.bookOnlineSettlements([note])
        XCTAssertEqual(free(e), 50, accuracy: 0.001)
    }

    func testTheServerListIsTheLastWord() throws {
        var e = try engine()
        _ = try listed(&e)
        e.keepListedGoods(known: ["mine-1"], live: [ServerOwnGoods(serverID: "mine-1", good: "flour", countryCode: "NO", quantity: 25)])
        XCTAssertEqual(free(e), 25, accuracy: 0.001)
        e.keepListedGoods(known: [], live: [ServerOwnGoods(serverID: "old-2", good: "flour", countryCode: "NO", quantity: 5)])
        XCTAssertEqual(free(e), 20, accuracy: 0.001)
        e.keepListedGoods(known: ["mine-1", "old-2"], live: [])
        XCTAssertEqual(free(e), 50, accuracy: 0.001)
    }

    func testWithdrawingALocalListingGivesTheGoodsBack() throws {
        var e = try engine()
        let id = try XCTUnwrap(e.listGoodsForSale(good: flour, quantity: 40, unitPrice: price(e), countryCode: "NO").listingID)
        XCTAssertEqual(free(e), 10, accuracy: 0.001)
        _ = e.withdrawMarketListing(id)
        XCTAssertEqual(free(e), 50, accuracy: 0.001)
    }

    func testAnOldSaveHasNothingHeld() throws {
        let e = try engine()
        XCTAssertTrue(e.listedGoodsRows.isEmpty)
        XCTAssertTrue(e.state.listedGoodsHolds.isEmpty)
    }
}
