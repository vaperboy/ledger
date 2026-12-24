import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class StorePlansTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.chain))) }
        for _ in 0..<2 { ScenarioTests.hire(&e, id, role: "barista") }
        ScenarioTests.play(&e, days: 28)
        return (e, id)
    }

    private func site(_ e: GameEngine, _ id: Int) throws -> StorePlans.Site {
        try XCTUnwrap(e.storeSites(companyID: id).first { $0.terms.deposit + $0.terms.fitOut < e.state.cash / 2 })
    }

    func testNeedReportsTheRealWeek() throws {
        let (e, id) = try cafe()
        let need = try XCTUnwrap(e.storeNeed(companyID: id))
        let week = try XCTUnwrap(e.state.company(id)).lastWeek
        XCTAssertEqual(need.turnedAwayPerDay, max(0, week.demand - week.units) / 7, accuracy: 0.001)
        XCTAssertEqual(need.cash, e.state.cash, accuracy: 0.001)
    }

    func testSitesReachPeopleAndShareMoreTheMoreStoresStandThere() throws {
        var (e, id) = try cafe()
        let first = try site(e, id)
        XCTAssertGreaterThan(first.customersPerDay, 0)
        XCTAssertGreaterThan(first.areaRentPerM2, 0)
        XCTAssertEqual(e.openStore(companyID: id, site: first, pace: .standard, buyMachines: false, hireTeam: false), .ok)
        let next = try XCTUnwrap(e.storeSites(companyID: id).first { $0.cityID == first.cityID && $0.id != first.id })
        XCTAssertGreaterThan(next.sharedShare, first.sharedShare)
    }

    func testFastBuildingWorkCostsMoreAndFinishesSooner() throws {
        let (e, id) = try cafe()
        let place = try site(e, id)
        let slow = try XCTUnwrap(e.storePreparation(companyID: id, site: place, pace: .standard))
        let fast = try XCTUnwrap(e.storePreparation(companyID: id, site: place, pace: .quick))
        XCTAssertLessThan(fast.fitOutWeeks, slow.fitOutWeeks)
        XCTAssertGreaterThan(fast.fitOutCost, slow.fitOutCost)
        XCTAssertGreaterThan(slow.people, 0)
    }

    func testOpeningWithMachinesAndTeamPaysForThemAndSellsAfterTheFitOut() throws {
        var (e, id) = try cafe()
        let place = try site(e, id)
        let prep = try XCTUnwrap(e.storePreparation(companyID: id, site: place, pace: .quick))
        let cash = e.state.cash
        let staff = e.state.staff(ofBusiness: id).count
        XCTAssertEqual(e.openStore(companyID: id, site: place, pace: .quick, buyMachines: true, hireTeam: true), .ok)
        XCTAssertLessThan(e.state.cash, cash - prep.fitOutCost - prep.deposit + 1)
        XCTAssertGreaterThan(e.state.staff(ofBusiness: id).count, staff)
        ScenarioTests.play(&e, days: 7 * (prep.fitOutWeeks + 2))
        let line = try XCTUnwrap(e.locationLines(companyID: id).first { !$0.isFlagship })
        XCTAssertEqual(line.status, .trading)
    }

    func testForecastIsLowerInABadYearAndStartsWithWhatYouPay() throws {
        let (e, id) = try cafe()
        let place = try site(e, id)
        let bad = try XCTUnwrap(e.storeForecast(companyID: id, site: place, pace: .standard, buy: false, year: .bad))
        let normal = try XCTUnwrap(e.storeForecast(companyID: id, site: place, pace: .standard, buy: false, year: .normal))
        let good = try XCTUnwrap(e.storeForecast(companyID: id, site: place, pace: .standard, buy: false, year: .good))
        XCTAssertEqual(normal.monthly.count, 24)
        XCTAssertGreaterThan(normal.upfront, 0)
        XCTAssertLessThan(bad.cumulative[23], normal.cumulative[23])
        XCTAssertLessThan(normal.cumulative[23], good.cumulative[23])
        XCTAssertLessThan(normal.monthly[0], 0)
    }

    func testYourOwnEmptyShopCanTakeTheStore() throws {
        var (e, id) = try cafe()
        XCTAssertTrue(e.ownStoreBuildings(companyID: id).isEmpty)
        let shop = BuildTestSupport.addBuilding(&e, kind: .shop)
        let own = try XCTUnwrap(e.ownStoreBuildings(companyID: id).first { $0.ref == shop })
        XCTAssertGreaterThan(own.fitOut, 0)
        try e.assignBusiness(building: shop, businessID: id).get()
        XCTAssertTrue(e.ownStoreBuildings(companyID: id).isEmpty)
        let line = try XCTUnwrap(e.locationLines(companyID: id).first { !$0.isFlagship })
        guard case .fittingOut(let weeks) = line.status else { return XCTFail("\(line.status)") }
        XCTAssertEqual(weeks, own.weeks)
    }
}
