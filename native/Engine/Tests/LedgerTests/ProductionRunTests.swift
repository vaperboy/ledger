import XCTest
import GameCore
@testable import Production

final class ProductionRunTests: XCTestCase {
    let catalogue = try! ProductionCatalogue.bundled()
    let owner = OwnerRef.player("p")
    let building = AssetRef(kind: .building, id: 1)
    func good(_ id: String) -> GoodID { GoodID(rawValue: id) }

    func stocked(_ items: [(String, Double, Double)], capacity: Double = 1_000_000) -> Warehouse {
        var w = Warehouse(owner: owner, building: building, capacity: capacity)
        for item in items { w = w.adding(StockMovement(good: good(item.0), quantity: item.1, unitCost: item.2), week: 0, catalogue: catalogue).warehouse }
        return w
    }

    func line(_ recipe: String, machines: Int, workers: Int, kind: ProductionMachineKind, wage: Double = 22.5) -> ProductionLine {
        ProductionLine(id: 1, building: building,
                       machines: (0..<machines).map { ProductionMachine(id: $0, kind: kind) },
                       workers: (0..<workers).map { ProductionWorker(id: $0, hourlyWage: wage) },
                       recipeID: recipe)
    }

    func testBakeBreadCostsInputsWagesAndWear() {
        let result = ProductionRun.week(line: line("bake-bread", machines: 1, workers: 6, kind: .oven), warehouse: stocked([("flour", 10000, 0.5)]), week: 0, catalogue: catalogue)
        XCTAssertEqual(result.batches, 10)
        XCTAssertEqual(result.limit, .machines)
        XCTAssertEqual(result.effects.inputCost, 5000, accuracy: 0.001)
        XCTAssertEqual(result.effects.totalWages, 3 * 8 * 10 * 22.5, accuracy: 0.001)
        let wear = catalogue.machineSpec(.oven)!.wearCostPerBatch * 10
        XCTAssertEqual(result.effects.wearCost, wear, accuracy: 0.001)
        let produced = result.effects.produced[0]
        XCTAssertEqual(produced.quantity, 1600 * 10 * (0.8 + 0.2), accuracy: 0.001)
        XCTAssertEqual(produced.unitCost * produced.quantity, 5000 + 5400 + wear, accuracy: 0.01)
        XCTAssertEqual(result.warehouse.quantity(of: good("flour")), 0, accuracy: 0.001)
        XCTAssertEqual(result.warehouse.quantity(of: good("bread")), produced.quantity, accuracy: 0.001)
    }

    func testWorkersLimitBatches() {
        let result = ProductionRun.week(line: line("bake-bread", machines: 2, workers: 3, kind: .oven), warehouse: stocked([("flour", 100000, 0.5)]), week: 0, catalogue: catalogue)
        XCTAssertEqual(result.batches, 5)
        XCTAssertEqual(result.limit, .workers)
    }

    func testInputsLimitBatches() {
        let result = ProductionRun.week(line: line("bake-bread", machines: 3, workers: 9, kind: .oven), warehouse: stocked([("flour", 2500, 0.5)]), week: 0, catalogue: catalogue)
        XCTAssertEqual(result.batches, 2)
        XCTAssertEqual(result.limit, .inputs)
        XCTAssertEqual(result.warehouse.quantity(of: good("flour")), 500, accuracy: 0.001)
    }

    func testConsumesFifoAndMixesCost() {
        var w = stocked([("flour", 1000, 0.4)])
        w = w.adding(StockMovement(good: good("flour"), quantity: 1000, unitCost: 0.8), week: 1, catalogue: catalogue).warehouse
        let result = ProductionRun.week(line: line("bake-bread", machines: 2, workers: 6, kind: .oven), warehouse: w, week: 2, catalogue: catalogue)
        XCTAssertEqual(result.batches, 2)
        XCTAssertEqual(result.effects.consumed.map(\.unitCost), [0.4, 0.8])
        XCTAssertEqual(result.effects.inputCost, 1200, accuracy: 0.001)
    }

    func testNoticesWhenIdle() {
        let base = stocked([])
        XCTAssertEqual(ProductionRun.week(line: ProductionLine(id: 1, building: building), warehouse: base, week: 0, catalogue: catalogue).effects.notices, [.noRecipeChosen])
        let noMachine = ProductionRun.week(line: line("bake-bread", machines: 0, workers: 3, kind: .oven), warehouse: base, week: 0, catalogue: catalogue)
        XCTAssertEqual(noMachine.effects.notices, [.noWorkingMachine(.oven)])
        let noWorkers = ProductionRun.week(line: line("bake-bread", machines: 1, workers: 2, kind: .oven), warehouse: base, week: 0, catalogue: catalogue)
        XCTAssertEqual(noWorkers.effects.notices, [.notEnoughWorkers(needed: 3, assigned: 2)])
        let noInput = ProductionRun.week(line: line("bake-bread", machines: 1, workers: 3, kind: .oven), warehouse: base, week: 0, catalogue: catalogue)
        XCTAssertEqual(noInput.effects.notices, [.inputShortage(good("flour"))])
        XCTAssertEqual(noInput.batches, 0)
    }

    func testStorageLimitsOutput() {
        let result = ProductionRun.week(line: line("bake-bread", machines: 1, workers: 6, kind: .oven), warehouse: stocked([("flour", 10000, 0.5)], capacity: 25), week: 0, catalogue: catalogue)
        XCTAssertEqual(result.limit, .storage)
        XCTAssertLessThan(result.batches, 10)
        XCTAssertLessThanOrEqual(result.warehouse.usedSpace(catalogue), 2000.0001)
    }

    func testFarmYieldIsSeasonal() {
        let farm = line("extract-grain", machines: 1, workers: 4, kind: .harvester)
        let autumn = ProductionRun.week(line: farm, warehouse: stocked([]), week: 30, catalogue: catalogue)
        let spring = ProductionRun.week(line: farm, warehouse: stocked([]), week: 1, catalogue: catalogue)
        XCTAssertEqual(autumn.batches, 10)
        XCTAssertEqual(autumn.effects.produced[0].quantity, 4000 * 10 * 2.4, accuracy: 0.01)
        XCTAssertEqual(spring.effects.produced[0].quantity, 4000 * 10 * 0.4, accuracy: 0.01)
        XCTAssertTrue(spring.effects.notices.contains(.outOfSeason(.spring)))
    }

    func testMachinesWearAndBreak() {
        var worn = line("bake-bread", machines: 1, workers: 6, kind: .oven)
        let result = ProductionRun.week(line: worn, warehouse: stocked([("flour", 10000, 0.5)]), week: 0, catalogue: catalogue)
        XCTAssertEqual(result.line.machines[0].condition, 1 - 10.0 / 1500, accuracy: 0.0001)
        worn.machines[0].condition = 0.05
        let broken = ProductionRun.week(line: worn, warehouse: stocked([("flour", 10000, 0.5)]), week: 0, catalogue: catalogue)
        XCTAssertEqual(broken.batches, 0)
        XCTAssertEqual(broken.effects.notices, [.noWorkingMachine(.oven)])
    }

    func testWornMachineReducesYield() {
        var tired = line("bake-bread", machines: 1, workers: 3, kind: .oven)
        tired.machines[0].condition = 0.5
        let result = ProductionRun.week(line: tired, warehouse: stocked([("flour", 1000, 0.5)]), week: 0, catalogue: catalogue)
        XCTAssertEqual(result.effects.produced[0].quantity, 1600 * 0.9, accuracy: 0.001)
    }

    func testTwoStepChainCarriesUnitCost() {
        let w0 = stocked([("sand", 300, 12), ("limestone", 30, 18)])
        let glass = ProductionRun.week(line: line("smelt-glass", machines: 1, workers: 6, kind: .furnace), warehouse: w0, week: 0, catalogue: catalogue)
        XCTAssertEqual(glass.batches, 8)
        let glassUnit = glass.effects.produced[0].unitCost
        XCTAssertGreaterThan(glassUnit, 0)
        let w1 = glass.warehouse.adding(StockMovement(good: good("timber"), quantity: 40, unitCost: 70), week: 1, catalogue: catalogue).warehouse
        let windows = ProductionRun.week(line: line("make-windows", machines: 1, workers: 6, kind: .workshop), warehouse: w1, week: 1, catalogue: catalogue)
        XCTAssertEqual(windows.batches, 10)
        XCTAssertEqual(windows.effects.consumed.filter { $0.good == good("glass") }.first?.unitCost ?? 0, glassUnit, accuracy: 0.0001)
        XCTAssertEqual(windows.effects.produced[0].good, good("windows"))
    }

    func testWagesSplitAcrossAssignedWorkers() {
        var l = line("bake-bread", machines: 1, workers: 0, kind: .oven)
        l = l.assigning(ProductionWorker(id: 1, hourlyWage: 10)).assigning(ProductionWorker(id: 2, hourlyWage: 20)).assigning(ProductionWorker(id: 3, hourlyWage: 30)).assigning(ProductionWorker(id: 3, hourlyWage: 99))
        XCTAssertEqual(l.workers.count, 3)
        let result = ProductionRun.week(line: l, warehouse: stocked([("flour", 1000, 0.5)]), week: 0, catalogue: catalogue)
        XCTAssertEqual(result.batches, 1)
        XCTAssertEqual(result.effects.wagesOwed.map(\.workerID), [1, 2, 3])
        let expectedWages: Double = 80 + 160 + 240
        XCTAssertEqual(result.effects.totalWages, expectedWages, accuracy: 0.001)
        XCTAssertEqual(l.releasing(workerID: 2).workers.count, 2)
    }

    func testFullChainMarginsAreProfitable() {
        let w = stocked([("grain", 3000, 0.3)])
        let flour = ProductionRun.week(line: line("mill-flour", machines: 1, workers: 2, kind: .mill), warehouse: w, week: 0, catalogue: catalogue)
        XCTAssertLessThan(flour.effects.produced[0].unitCost, catalogue.good(good("flour"))!.basePrice)
    }
}
