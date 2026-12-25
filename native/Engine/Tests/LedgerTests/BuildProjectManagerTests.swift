import XCTest
import GameCore
import Finance
import Property
@testable import Simulation

final class BuildProjectManagerTests: XCTestCase {
    private func start(_ e: inout GameEngine, kind: BuildingKind = .house, floors: Int = 1) throws -> (project: Int, plan: ConstructionPlan, plot: AssetRef) {
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: kind).get()
        let plan = ConstructionPlanner.plan(kind: kind, scope: .newBuilding(floors: floors), luxury: 1, country: e.state.homeCountryCode, tuning: BuildTestSupport.rules(e).property)
        let project = try e.startBuild(plot: plot, kind: kind, floors: floors, mode: .projectManager).get()
        return (project, plan, plot)
    }

    func testTheEighteenPercentFeeIsPaidUpFrontTogetherWithThePermit() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .house).get()
        let plan = ConstructionPlanner.plan(kind: .house, scope: .newBuilding(floors: 1), luxury: 1, country: e.state.homeCountryCode, tuning: BuildTestSupport.rules(e).property)
        let before = e.state.cash
        _ = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager).get()
        XCTAssertEqual(before - e.state.cash, (plan.permit?.fee ?? 0) + plan.buildCost * 0.18, accuracy: 2)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testTheManagerBuysMaterialsAndPaysTheCrewWeeklyAndTheHouseGetsBuilt() throws {
        var e = try BuildTestSupport.engine()
        let started = try start(&e)
        let afterStart = e.state.cash
        var weeks = 0
        while e.state.buildProject(started.project) != nil, weeks < 60 {
            BuildTestSupport.week(&e)
            weeks += 1
        }
        XCTAssertEqual(weeks, started.plan.permitWeeks + started.plan.weeks)
        let house = try XCTUnwrap(e.state.buildingsOwned().first)
        XCTAssertEqual(house.kind, .house)
        XCTAssertEqual(house.buildCost, started.plan.buildCost * 1.18, accuracy: 1)
        let spent = afterStart - e.state.cash
        XCTAssertEqual(spent - (e.state.books.totals.year["oth"] ?? 0), started.plan.buildCost, accuracy: started.plan.buildCost * 0.02 + 20_000, "materials plus crew, bought at market cost from the account")
        XCTAssertTrue(e.state.builderCrew().isEmpty, "the project manager brings the crew")
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testTheManagerBuysOnlyWhatTheFinishedShareNeeds() throws {
        var e = try BuildTestSupport.engine()
        let started = try start(&e)
        BuildTestSupport.week(&e, count: started.plan.permitWeeks + 2)
        let record = try XCTUnwrap(e.state.buildProject(started.project))
        let share = record.project.progress
        XCTAssertEqual(share, 2 / Double(started.plan.weeks), accuracy: 0.001)
        for (good, needed) in started.plan.materials {
            XCTAssertLessThanOrEqual(record.project.delivered[good] ?? 0, Int((Double(needed) * (share + 1 / Double(started.plan.weeks))).rounded(.up)))
        }
    }

    func testTheProjectManagerNeedsNoStockAndNoBuilders() throws {
        var e = try BuildTestSupport.engine()
        let started = try start(&e)
        XCTAssertEqual(e.state.stockHeld(of: .bricks), 0)
        BuildTestSupport.week(&e, count: started.plan.permitWeeks + 3)
        XCTAssertGreaterThan(try XCTUnwrap(e.state.buildProject(started.project)).project.progress, 0)
    }

    func testAFactoryBuiltByAProjectManagerCostsTheFeeOnTopAndEndsAsAFactory() throws {
        var e = try BuildTestSupport.engine()
        let started = try start(&e, kind: .factory)
        var weeks = 0
        while e.state.buildProject(started.project) != nil, weeks < 140 {
            BuildTestSupport.week(&e)
            weeks += 1
        }
        let factory = try XCTUnwrap(e.state.buildingsOwned().first)
        XCTAssertEqual(factory.kind, .factory)
        XCTAssertEqual(factory.capacity(), 1200)
        XCTAssertGreaterThan(weeks, 50)
        XCTAssertEqual(factory.buildCost, started.plan.buildCost * 1.18, accuracy: 1)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testStartingNeedsTheUpfrontMoney() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .factory).get()
        e.update { s, _, _ in Ledger.set(&s, to: 100) }
        XCTAssertEqual(e.startBuild(plot: plot, kind: .factory, floors: 1, mode: .projectManager).failure, .notEnoughCash)
        XCTAssertTrue(e.state.buildProjects.isEmpty)
        XCTAssertEqual(e.state.cash, 100)
    }
}
