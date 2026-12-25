import XCTest
import GameCore
import Finance
import Property
@testable import Simulation

final class BuildUpgradeTests: XCTestCase {
    private func builtHouse(_ e: inout GameEngine) -> AssetRef {
        BuildTestSupport.addBuilding(&e, kind: .house, floors: 1)
    }

    func testAddingAFloorSelfManagedUsesHeldMaterialsAndRaisesTheFloorCount() throws {
        var e = try BuildTestSupport.engine()
        let house = builtHouse(&e)
        let tuning = BuildTestSupport.rules(e).property
        let plan = ConstructionPlanner.plan(kind: .house, scope: .addFloors(count: 1), luxury: 1, country: e.state.homeCountryCode, tuning: tuning)
        BuildTestSupport.stockYard(&e, materials: plan.materials)
        let builders = BuildTestSupport.hireBuilders(&e, count: plan.crewNeeded)
        let before = try XCTUnwrap(e.state.building(house))
        let project = try e.upgradeBuilding(house, scope: .addFloors(count: 1), mode: .selfManaged).get()
        try e.assignBuildCrew(projectID: project, personIDs: builders).get()
        var weeks = 0
        while e.state.buildProject(project) != nil, weeks < 80 {
            BuildTestSupport.week(&e)
            weeks += 1
        }
        let after = try XCTUnwrap(e.state.building(house))
        XCTAssertEqual(after.floors, 2)
        XCTAssertEqual(after.buildCost, before.buildCost + plan.buildCost, accuracy: 1)
        XCTAssertEqual(weeks, plan.permitWeeks + plan.weeks)
        XCTAssertEqual(e.state.buildingsOwned().count, 1)
        XCTAssertGreaterThan(e.state.buildingValue(house), 0)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testRaisingLuxuryWithAProjectManagerPaysTheFeeAndRaisesTheLevel() throws {
        var e = try BuildTestSupport.engine()
        let house = builtHouse(&e)
        let cash = e.state.cash
        let project = try e.upgradeBuilding(house, scope: .raiseLuxury(floors: 1, from: 1), luxury: 2, mode: .projectManager).get()
        let record = try XCTUnwrap(e.state.buildProject(project))
        XCTAssertEqual(cash - e.state.cash, record.project.plan.buildCost * 0.18, accuracy: 2, "an upgrade needs no permit")
        var weeks = 0
        while e.state.buildProject(project) != nil, weeks < 40 {
            BuildTestSupport.week(&e)
            weeks += 1
        }
        XCTAssertEqual(e.state.building(house)?.luxury, 2)
    }

    func testAddingRoomsWorksForApartmentsButNotForHouses() throws {
        var e = try BuildTestSupport.engine()
        let apartments = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 2)
        let house = builtHouse(&e)
        XCTAssertEqual(e.upgradeBuilding(house, scope: .addRooms(count: 2), mode: .projectManager).failure, .notAllowedHere)
        let project = try e.upgradeBuilding(apartments, scope: .addRooms(count: 2), mode: .projectManager).get()
        var weeks = 0
        while e.state.buildProject(project) != nil, weeks < 40 {
            BuildTestSupport.week(&e)
            weeks += 1
        }
        XCTAssertEqual(e.state.building(apartments)?.extraRooms, 2)
    }

    func testUpgradeIsRefusedBeyondTheFloorLimitWhenBusyOrNotOwned() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house, floors: 2)
        XCTAssertEqual(e.upgradeBuilding(house, scope: .addFloors(count: 1), mode: .projectManager).failure, .notAllowedHere)
        XCTAssertEqual(e.upgradeBuilding(AssetRef(kind: .building, id: 31_337), scope: .addFloors(count: 1), mode: .projectManager).failure, .buildingNotOwned)
        let low = builtHouse(&e)
        _ = try e.upgradeBuilding(low, scope: .addFloors(count: 1), mode: .projectManager).get()
        XCTAssertEqual(e.upgradeBuilding(low, scope: .raiseLuxury(floors: 1, from: 1), luxury: 2, mode: .projectManager).failure, .projectBusy)
    }

    func testNewBuildsAreRefusedForTooSmallPlotsWrongFloorsAndBusyPlots() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .house).get()
        let why = try XCTUnwrap(e.buildKinds(forPlot: plot).first { $0.kind == .factory }?.zoneRefusal)
        XCTAssertEqual(e.startBuild(plot: plot, kind: .factory, floors: 1, mode: .projectManager).failure, .zone(why))
        XCTAssertEqual(e.startBuild(plot: plot, kind: .house, floors: 5, mode: .projectManager).failure, .wrongFloors)
        XCTAssertEqual(e.startBuild(plot: AssetRef(kind: .plot, id: 55_555), kind: .house, floors: 1, mode: .projectManager).failure, .plotNotOwned)
        _ = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager).get()
        XCTAssertEqual(e.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager).failure, .plotBusy)
    }

    func testALargeCheapPlotCannotBeUsedForAnExpensiveKindOfBuilding() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let farmPlot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .farm).get()
        let why = try XCTUnwrap(e.buildKinds(forPlot: farmPlot).first { $0.kind == .casino }?.zoneRefusal)
        XCTAssertEqual(e.startBuild(plot: farmPlot, kind: .casino, floors: 1, mode: .projectManager).failure, .zone(why))
    }
}
