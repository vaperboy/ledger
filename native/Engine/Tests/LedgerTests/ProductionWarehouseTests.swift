import XCTest
import GameCore
@testable import Production

final class ProductionWarehouseTests: XCTestCase {
    let catalogue = try! ProductionCatalogue.bundled()
    let owner = OwnerRef.player("p")
    let building = AssetRef(kind: .building, id: 1)
    func good(_ id: String) -> GoodID { GoodID(rawValue: id) }
    func empty(_ capacity: Double) -> Warehouse { Warehouse(owner: owner, building: building, capacity: capacity) }

    func testAddStoresLotWithOwnerAndCost() {
        let result = empty(100).adding(StockMovement(good: good("steel"), quantity: 10, unitCost: 100), week: 3, catalogue: catalogue)
        XCTAssertEqual(result.stored, 10)
        XCTAssertEqual(result.warehouse.lots.first?.owner, owner)
        XCTAssertEqual(result.warehouse.lots.first?.unitCost, 100)
        XCTAssertEqual(result.warehouse.lots.first?.assetRef.kind, .stockLot)
        XCTAssertEqual(result.warehouse.usedSpace(catalogue), 3, accuracy: 0.0001)
    }

    func testCapacityLimitsStorage() {
        let result = empty(5).adding(StockMovement(good: good("timber"), quantity: 8, unitCost: 70), week: 1, catalogue: catalogue)
        XCTAssertEqual(result.stored, 5, accuracy: 0.0001)
        XCTAssertEqual(result.rejected, 3, accuracy: 0.0001)
        let full = result.warehouse.adding(StockMovement(good: good("timber"), quantity: 1, unitCost: 70), week: 1, catalogue: catalogue)
        XCTAssertEqual(full.stored, 0)
        XCTAssertEqual(full.warehouse, result.warehouse)
    }

    func testFifoTakesOldestFirstAndKeepsRest() {
        var w = empty(1000)
        w = w.adding(StockMovement(good: good("steel"), quantity: 10, unitCost: 100), week: 2, catalogue: catalogue).warehouse
        w = w.adding(StockMovement(good: good("steel"), quantity: 10, unitCost: 200), week: 1, catalogue: catalogue).warehouse
        let taken = StockConsumption.fifo(good: good("steel"), quantity: 15, from: w.lots)
        XCTAssertEqual(taken.taken.map(\.unitCost), [200, 100])
        XCTAssertEqual(taken.totalCost, 10 * 200 + 5 * 100, accuracy: 0.0001)
        XCTAssertEqual(taken.lots.map(\.quantity), [5])
        XCTAssertEqual(taken.shortfall, 0)
    }

    func testFifoReportsShortfall() {
        let taken = StockConsumption.fifo(good: good("steel"), quantity: 5, from: [])
        XCTAssertEqual(taken.shortfall, 5)
    }

    func testPerishableGoodsSpoilGraduallyAndExpire() {
        var w = empty(100000)
        w = w.adding(StockMovement(good: good("milk"), quantity: 1000, unitCost: 0.5), week: 0, catalogue: catalogue).warehouse
        w = w.adding(StockMovement(good: good("steel"), quantity: 10, unitCost: 100), week: 0, catalogue: catalogue).warehouse
        let first = w.spoiling(week: 0, catalogue: catalogue)
        XCTAssertEqual(first.warehouse.quantity(of: good("milk")), 800, accuracy: 0.0001)
        XCTAssertEqual(first.writeOffs.first?.value ?? 0, 100, accuracy: 0.0001)
        XCTAssertEqual(first.warehouse.quantity(of: good("steel")), 10)
        let expired = w.spoiling(week: 1, catalogue: catalogue)
        XCTAssertEqual(expired.warehouse.quantity(of: good("milk")), 0)
        XCTAssertEqual(expired.writeOffs.first?.quantity ?? 0, 1000, accuracy: 0.0001)
    }
}

final class ProductionColdAndTownTests: XCTestCase {
    let catalogue = try! ProductionCatalogue.bundled()
    let owner = OwnerRef.player("p")
    let building = AssetRef(kind: .building, id: 1)
    func good(_ id: String) -> GoodID { GoodID(rawValue: id) }

    func testColdStorageStopsGradualSpoilageAndExtendsShelfLife() {
        var cold = Warehouse(owner: owner, building: building, capacity: 100000, isCold: true)
        cold = cold.adding(StockMovement(good: good("milk"), quantity: 1000, unitCost: 0.5), week: 0, catalogue: catalogue).warehouse
        XCTAssertEqual(cold.spoiling(week: 1, catalogue: catalogue).warehouse.quantity(of: good("milk")), 1000)
        XCTAssertEqual(cold.spoiling(week: 4, catalogue: catalogue).warehouse.quantity(of: good("milk")), 0)
    }

    func testTownBuysLeftoversAtFortyPercent() {
        var w = Warehouse(owner: owner, building: building, capacity: 100000)
        w = w.adding(StockMovement(good: good("steel"), quantity: 10, unitCost: 100), week: 0, catalogue: catalogue).warehouse
        XCTAssertEqual(TownWholesale.unitPrice(of: good("steel"), catalogue: catalogue) ?? 0, 920, accuracy: 0.0001)
        let sale = TownWholesale.buyLeftovers(good: good("steel"), quantity: 4, from: w, catalogue: catalogue)
        XCTAssertEqual(sale.revenue, 3680, accuracy: 0.0001)
        XCTAssertEqual(sale.profit, 3680 - 400, accuracy: 0.0001)
        XCTAssertEqual(sale.warehouse.quantity(of: good("steel")), 6)
        let rest = TownWholesale.buyAllLeftovers(good: good("steel"), from: sale.warehouse, catalogue: catalogue)
        XCTAssertEqual(rest.warehouse.lots.count, 0)
        XCTAssertEqual(rest.shortfall, 0)
    }
}
