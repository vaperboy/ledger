import XCTest
import GameCore
import Finance
import Property
import Production
@testable import Simulation

final class ProductionStockTests: XCTestCase {
    private let bread = GoodID(rawValue: "bread")
    private let grain = GoodID(rawValue: "grain")

    func testTheTownBuysLeftoversAtFortyPercentOfTheBasePrice() throws {
        var e = try BuildTestSupport.engine()
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        _ = try e.buyStockFromTown(good: bread, quantity: 1000, building: farm).get()
        let price = BuildTestSupport.rules(e).production.good(bread)!.basePrice
        let cash = e.state.cash
        let revenue = try e.sellLeftoversToTown(building: farm, good: bread, quantity: 400).get()
        XCTAssertEqual(revenue, 400 * price * 0.4, accuracy: 0.01)
        XCTAssertEqual(e.state.cash - cash, revenue, accuracy: 1)
        XCTAssertEqual(e.state.stock(of: bread, in: farm), 600, accuracy: 0.001)
        let rest = try e.sellLeftoversToTown(building: farm, good: bread).get()
        XCTAssertEqual(rest, 600 * price * 0.4, accuracy: 0.01)
        XCTAssertEqual(e.state.stock(of: bread, in: farm), 0)
        XCTAssertEqual(e.sellLeftoversToTown(building: farm, good: bread).failure, .notEnoughStock)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testSellingNeedsAStorageBuildingAndAKnownGood() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house)
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        XCTAssertEqual(e.sellLeftoversToTown(building: house, good: bread).failure, .notAStorageBuilding)
        XCTAssertEqual(e.sellLeftoversToTown(building: farm, good: GoodID(rawValue: "unobtainium")).failure, .unknownGood)
    }

    func testSoldLeftoversLeaveTheBooksAtCostAndComeBackAtTheTownPrice() throws {
        var e = try BuildTestSupport.engine()
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        _ = try e.buyStockFromTown(good: bread, quantity: 1000, building: farm).get()
        let worth = e.netWorth.total
        _ = try e.sellLeftoversToTown(building: farm, good: bread).get()
        XCTAssertEqual(worth - e.netWorth.total, 1000 * BuildTestSupport.rules(e).production.good(bread)!.basePrice * 0.6, accuracy: 2)
    }

    func testStockMovesBetweenBuildingsKeepingCostAndAge() throws {
        var e = try BuildTestSupport.engine()
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        let warehouse = BuildTestSupport.addBuilding(&e, kind: .warehouse)
        _ = try e.buyStockFromTown(good: grain, quantity: 5000, building: farm).get()
        BuildTestSupport.week(&e, count: 3)
        let before = try XCTUnwrap(e.state.stockLots(in: farm).first)
        let held = before.quantity
        try e.moveStock(good: grain, quantity: 2000, from: farm, to: warehouse).get()
        XCTAssertEqual(e.state.stock(of: grain, in: farm), held - 2000, accuracy: 0.001)
        let moved = try XCTUnwrap(e.state.stockLots(in: warehouse).first)
        XCTAssertEqual(moved.quantity, 2000, accuracy: 0.001)
        XCTAssertEqual(moved.unitCost, before.unitCost)
        XCTAssertEqual(moved.receivedWeek, before.receivedWeek)
        XCTAssertEqual(e.moveStock(good: grain, quantity: 99_999_999, from: farm, to: warehouse).failure, .notEnoughStock)
        XCTAssertEqual(e.moveStock(good: grain, quantity: 1, from: farm, to: farm).failure, .notAStorageBuilding)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testStockMovesOnlyIntoWhatFits() throws {
        var e = try BuildTestSupport.engine()
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        let warehouse = BuildTestSupport.addBuilding(&e, kind: .warehouse)
        let capacity = Double(try XCTUnwrap(e.state.building(warehouse)).capacity()) * GameState.storageVolumePerSquareMetre
        let cubic = BuildTestSupport.rules(e).production.good(GoodID(rawValue: "logs"))!
        let quantity = capacity / cubic.volume + 10
        let tuning = BuildTestSupport.rules(e).property
        e.update { s, _, _ in
            var w = s.warehouse(of: s.building(farm)!, tuning: tuning)
            w.capacity = .infinity
            w.lots = [StockLot(id: s.makeID(), good: cubic.id, quantity: quantity, unitCost: 1, owner: s.playerOwner, receivedWeek: 0)]
            s.store(w)
        }
        XCTAssertEqual(e.moveStock(good: cubic.id, quantity: quantity, from: farm, to: warehouse).failure, .notEnoughRoom)
        XCTAssertEqual(e.state.stock(of: cubic.id, in: warehouse), 0)
    }

    func testBuyingGoodsIsCheckedForRoomCashAndPlace() throws {
        var e = try BuildTestSupport.engine()
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        XCTAssertEqual(e.buyStockFromTown(good: grain, quantity: 10).failure, .notAStorageBuilding, "only building goods can sit in the yard")
        XCTAssertEqual(e.buyStockFromTown(good: grain, quantity: 1e12, building: farm).failure, .notEnoughRoom)
        XCTAssertEqual(e.buyStockFromTown(good: grain, quantity: -3, building: farm).failure, .unknownGood)
        let house = BuildTestSupport.addBuilding(&e, kind: .house)
        XCTAssertEqual(e.buyStockFromTown(good: grain, quantity: 10, building: house).failure, .notAStorageBuilding)
        e.update { s, _, _ in Ledger.set(&s, to: 1) }
        XCTAssertEqual(e.buyStockFromTown(good: grain, quantity: 100_000, building: farm).failure, .notEnoughCash)
        let cash = e.state.cash
        _ = try e.buyStockFromTown(good: .bricks, quantity: 0.0001).get()
        XCTAssertEqual(e.state.cash, cash, accuracy: 1)
    }

    func testPerishableGoodsSpoilInAWarehouseAndLastLongerInACold() throws {
        var e = try BuildTestSupport.engine()
        let plain = BuildTestSupport.addBuilding(&e, kind: .warehouse)
        let cold = BuildTestSupport.addBuilding(&e, kind: .warehouse)
        let fee = try e.installColdStorage(building: cold).get()
        XCTAssertEqual(fee, e.state.building(cold)!.buildCost * 0.2, accuracy: 1)
        XCTAssertTrue(e.state.isCold(cold))
        _ = try e.buyStockFromTown(good: bread, quantity: 500, building: plain).get()
        _ = try e.buyStockFromTown(good: bread, quantity: 500, building: cold).get()
        BuildTestSupport.week(&e, count: 2)
        XCTAssertEqual(e.state.stock(of: bread, in: plain), 0, "bread keeps one week without cold")
        XCTAssertEqual(e.state.stock(of: bread, in: cold), 500, accuracy: 0.001)
        BuildTestSupport.week(&e, count: 3)
        XCTAssertEqual(e.state.stock(of: bread, in: cold), 0, "even cold bread is gone after four weeks")
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testColdStorageCostsOnceAndOnlyForStorageBuildings() throws {
        var e = try BuildTestSupport.engine()
        let warehouse = BuildTestSupport.addBuilding(&e, kind: .warehouse)
        let house = BuildTestSupport.addBuilding(&e, kind: .house)
        XCTAssertEqual(e.installColdStorage(building: house).failure, .notAStorageBuilding)
        _ = try e.installColdStorage(building: warehouse).get()
        XCTAssertEqual(e.installColdStorage(building: warehouse).failure, .alreadyCold)
        e.update { s, _, _ in Ledger.set(&s, to: 1) }
        let other = BuildTestSupport.addBuilding(&e, kind: .warehouse)
        XCTAssertEqual(e.installColdStorage(building: other).failure, .notEnoughCash)
    }

    func testSpoilageWritesDownTheNetWorthOfTheGoodsLost() throws {
        var e = try BuildTestSupport.engine()
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        _ = try e.buyStockFromTown(good: bread, quantity: 1000, building: farm).get()
        let value = e.state.stockValue()
        e.update { s, _, _ in Ledger.set(&s, to: 0) }
        let worth = e.netWorth.total
        BuildTestSupport.week(&e, count: 2)
        XCTAssertEqual(e.state.stockValue(), 0)
        XCTAssertLessThan(e.netWorth.total, worth - value * 0.9)
    }
}
