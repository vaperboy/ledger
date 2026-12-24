import XCTest
import GameCore
import Finance
import Property
@testable import Simulation

final class BuildSelfManagedTests: XCTestCase {
    private func start(_ e: inout GameEngine, floors: Int = 1, stocked: Bool = true, crew: Int = 4) throws -> (project: Int, plot: AssetRef, plan: ConstructionPlan, builders: [Int]) {
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Riverside", intendedKind: .house).get()
        let tuning = BuildTestSupport.rules(e).property
        let plan = ConstructionPlanner.plan(kind: .house, scope: .newBuilding(floors: floors), luxury: 1, country: e.state.homeCountryCode, tuning: tuning)
        if stocked { BuildTestSupport.stockYard(&e, materials: plan.materials) }
        let builders = BuildTestSupport.hireBuilders(&e, count: crew)
        let project = try e.startBuild(plot: plot, kind: .house, floors: floors, mode: .selfManaged).get()
        try e.assignBuildCrew(projectID: project, personIDs: builders).get()
        return (project, plot, plan, builders)
    }

    func testStartingPaysThePermitAndWaitsForItWithoutTouchingMaterials() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Riverside", intendedKind: .house).get()
        let before = e.state.cash
        let project = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .selfManaged).get()
        let record = try XCTUnwrap(e.state.buildProject(project))
        XCTAssertEqual(record.project.state, .waitingForPermit)
        XCTAssertEqual(before - e.state.cash, record.project.plan.permit?.fee ?? -1, accuracy: 1)
        XCTAssertEqual(record.project.projectManagerFee, 0)
        XCTAssertNotNil(e.state.plot(plot))
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testTheHouseIsBuiltFromHeldMaterialsAndHiredCrewAndBecomesABuildingInHoldings() throws {
        var e = try BuildTestSupport.engine()
        let started = try start(&e)
        let cashAtStart = e.state.cash
        var weeks = 0
        while e.state.buildProject(started.project) != nil, weeks < 60 {
            BuildTestSupport.week(&e)
            weeks += 1
        }
        let expected = started.plan.permitWeeks + started.plan.weeks
        XCTAssertEqual(weeks, expected, "permit weeks first, then the planned build weeks")
        let house = try XCTUnwrap(e.state.buildingsOwned().first)
        XCTAssertEqual(house.kind, .house)
        XCTAssertEqual(house.floors, 1)
        XCTAssertEqual(house.luxury, 1)
        XCTAssertEqual(house.owner, e.state.playerOwner)
        XCTAssertEqual(house.plot.id, started.plot.id)
        XCTAssertEqual(house.buildCost, started.plan.buildCost, accuracy: 0.5)
        XCTAssertGreaterThan(house.condition, 90)
        XCTAssertNil(e.state.plot(started.plot), "the plot became the building")
        XCTAssertEqual(e.state.stockHeld(of: .cement), 0, "the materials were used")
        let crewPaid = e.state.builderWeeklyPay * Double(weeks)
        XCTAssertGreaterThanOrEqual(cashAtStart - e.state.cash, crewPaid - Double(weeks) * 4)
        XCTAssertLessThan(cashAtStart - e.state.cash, crewPaid + 50_000, "only the crew was paid while building, the materials were already held")
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testWithoutMaterialsTheProjectWaitsAndTheDelayIsCounted() throws {
        var e = try BuildTestSupport.engine()
        let started = try start(&e, stocked: false)
        BuildTestSupport.week(&e, count: started.plan.permitWeeks + 5)
        var record = try XCTUnwrap(e.state.buildProject(started.project))
        XCTAssertEqual(record.project.state, .waitingForMaterials)
        XCTAssertEqual(record.project.progress, 0)
        XCTAssertGreaterThanOrEqual(record.project.delayedWeeks, 5)
        BuildTestSupport.stockYard(&e, materials: started.plan.materials)
        BuildTestSupport.week(&e)
        record = try XCTUnwrap(e.state.buildProject(started.project))
        XCTAssertEqual(record.project.state, .building)
        XCTAssertGreaterThan(record.project.progress, 0)
    }

    func testWithoutBuildersNothingIsBuilt() throws {
        var e = try BuildTestSupport.engine()
        let started = try start(&e, crew: 0)
        BuildTestSupport.week(&e, count: started.plan.permitWeeks + 4)
        let record = try XCTUnwrap(e.state.buildProject(started.project))
        XCTAssertEqual(record.project.progress, 0)
        XCTAssertEqual(record.project.crewAssigned, 0)
        XCTAssertGreaterThanOrEqual(record.project.delayedWeeks, 4)
    }

    func testAHalfCrewBuildsAtHalfSpeed() throws {
        var e = try BuildTestSupport.engine()
        let started = try start(&e, crew: 2)
        BuildTestSupport.week(&e, count: started.plan.permitWeeks + 4)
        let record = try XCTUnwrap(e.state.buildProject(started.project))
        XCTAssertEqual(record.project.progress, 4 / Double(started.plan.weeks) * 0.5, accuracy: 0.001)
    }

    func testMaterialsAreTakenFromTheStockLotsOfAnyWarehouseOldestFirst() throws {
        var e = try BuildTestSupport.engine()
        let warehouse = BuildTestSupport.addBuilding(&e, kind: .warehouse)
        _ = e.buyStockFromTown(good: .bricks, quantity: 100, building: warehouse)
        BuildTestSupport.week(&e)
        _ = e.buyStockFromTown(good: .bricks, quantity: 100)
        XCTAssertEqual(e.state.stockHeld(of: .bricks), 200)
        let taken = e.update2 { $0.consumeStock(good: .bricks, quantity: 150) }
        XCTAssertEqual(taken.taken.reduce(0) { $0 + $1.quantity }, 150)
        XCTAssertEqual(e.state.stockHeld(of: .bricks), 50)
        XCTAssertEqual(e.state.stock(of: .bricks, in: warehouse), 0, "the older lot in the warehouse went first")
    }
}

extension GameEngine {
    mutating func update2<T>(_ body: (inout GameState) -> T) -> T {
        var out: T?
        update { s, _, _ in out = body(&s) }
        return out!
    }
}
