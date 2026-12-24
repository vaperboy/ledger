import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation
@testable import Events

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
        XCTAssertEqual(e.openStore(companyID: id, site: first, choices: StorePlans.Choices(buyMachines: false, hireTeam: false)), .ok)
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
        XCTAssertEqual(e.openStore(companyID: id, site: place, choices: StorePlans.Choices(pace: .quick)), .ok)
        XCTAssertLessThan(e.state.cash, cash - prep.fitOutCost - prep.deposit + 1)
        XCTAssertGreaterThan(e.state.staff(ofBusiness: id).count, staff)
        ScenarioTests.play(&e, days: 7 * (prep.fitOutWeeks + 2))
        let line = try XCTUnwrap(e.locationLines(companyID: id).first { !$0.isFlagship })
        XCTAssertEqual(line.status, .trading)
    }

    func testSalesNeededCoversTheMonthlyCostsOfTheStore() throws {
        let (e, id) = try cafe()
        let place = try site(e, id)
        let prep = try XCTUnwrap(e.storePreparation(companyID: id, site: place, pace: .standard))
        let sales = try XCTUnwrap(prep.salesADayToBreakEven(monthlyRent: place.terms.monthlyRent))
        XCTAssertGreaterThan(sales, 0)
        XCTAssertEqual(sales * prep.marginPerSale * 365 / 12, place.terms.monthlyRent + prep.monthlyWages + prep.monthlyOverhead, accuracy: 1)
    }

    func testAPersonMovedOverWorksInTheNewStore() throws {
        var (e, id) = try cafe()
        let place = try site(e, id)
        let person = try XCTUnwrap(e.state.staff(ofBusiness: id).first { $0.role == "barista" })
        XCTAssertEqual(e.openStore(companyID: id, site: place, choices: StorePlans.Choices(hireTeam: false, bring: person.id)), .ok)
        ScenarioTests.play(&e, days: 7 * 17)
        let line = try XCTUnwrap(e.locationLines(companyID: id).first { !$0.isFlagship })
        if e.state.staff(ofBusiness: id).contains(where: { $0.id == person.id }) { XCTAssertEqual(line.status, .trading) }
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

    func testAListedPlaceTakenAsAnotherStoreKeepsTheFirst() throws {
        var (e, id) = try cafe()
        let home = e.state.premises(ofBusiness: id).building
        let offer = try XCTUnwrap(e.placeDirectory().first { o in e.placeCandidates(for: o, another: true).contains { $0.companyID == id && $0.canRent } })
        XCTAssertEqual(e.takePlace(companyID: id, offer: offer, buy: false, receiptCompanyID: id, another: true).result, .ok)
        XCTAssertEqual(e.state.premises(ofBusiness: id).building, home)
        XCTAssertEqual(e.locationLines(companyID: id).count, 2)
        XCTAssertFalse(Stores.isMoving(e.state, businessID: id))
    }

    func testBuyingTheBuildingKeepsFastWorkMachinesAndTeam() throws {
        var (e, id) = try cafe()
        let place = try XCTUnwrap(e.storeSites(companyID: id).first { $0.terms.purchasePrice < e.state.cash / 4 })
        let prep = try XCTUnwrap(e.storePreparation(companyID: id, site: place, pace: .quick))
        let staff = e.state.staff(ofBusiness: id).count
        let choices = StorePlans.Choices(pace: .quick)
        _ = try e.signPremisesContract(companyID: id, listing: place.listing, financing: .sellerContract, cityID: place.cityID, choices: choices).get()
        XCTAssertGreaterThan(e.state.staff(ofBusiness: id).count, staff)
        let line = try XCTUnwrap(e.locationLines(companyID: id).first { !$0.isFlagship })
        guard case .fittingOut(let weeks) = line.status else { return XCTFail("\(line.status)") }
        XCTAssertEqual(weeks, prep.fitOutWeeks)
    }

    private func opened(_ e: GameEngine, _ id: Int, at site: StorePlans.Site) -> (GameEngine, AssetRef) {
        var x = e
        XCTAssertEqual(x.openStore(companyID: id, site: site, choices: StorePlans.Choices()), .ok)
        for _ in 0..<20 where x.locationLines(companyID: id).contains(where: { if case .fittingOut = $0.status { return true } else { return false } }) {
            ScenarioTests.play(&x, days: 7)
        }
        return (x, site.listing.building)
    }

    private func chainFactor(_ e: GameEngine, _ id: Int) throws -> Double {
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        return try XCTUnwrap(DemandModel.compute(co, bd, World(state: e.state, data: e.data)).parts.first { $0.name == "chain" }).value
    }

    func testAStoreNobodyPassesBuildsLessOfAChainThanOneInABusyPlace() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in s.cash += 1e8 }
        let sites = e.storeSites(companyID: id).sorted { ($0.customersPerDay, $0.id) < ($1.customersPerDay, $1.id) }
        let quiet = opened(e, id, at: try XCTUnwrap(sites.first)).0
        let busy = opened(e, id, at: try XCTUnwrap(sites.last)).0
        XCTAssertLessThan(try chainFactor(quiet, id), try chainFactor(busy, id))
        XCTAssertLessThan(try chainFactor(quiet, id), 1.02)
    }

    func testTheTeamHiredForAStoreWorksThere() throws {
        let (e, id) = try cafe()
        let before = Set(e.state.staff(ofBusiness: id).map(\.id))
        let (after, building) = opened(e, id, at: try site(e, id))
        let new = after.state.staff(ofBusiness: id).filter { !before.contains($0.id) }
        XCTAssertFalse(new.isEmpty)
        for person in new { XCTAssertEqual(person.value("st").int, building.id) }
    }

    func testASiteOfferedBySomeoneNamesNoRentDiscount() throws {
        let (e, id) = try cafe()
        let offer = try XCTUnwrap(StrategicDecisions.byID["g_location"])
        let text = offer.body(try XCTUnwrap(e.state.company(id)), .object(["city": .string("bergen"), "cn": .string("Bergen")]), e.homeCurrency)
        XCTAssertTrue(text.contains("at the normal rent"), text)
        XCTAssertFalse(text.contains("%"), text)
    }

    func testAPlaceNeedingMoreSalesThanItGetsIsWarnedAbout() throws {
        let (e, id) = try cafe()
        let place = try site(e, id)
        let prep = try XCTUnwrap(e.storePreparation(companyID: id, site: place, pace: .standard))
        let needed = try XCTUnwrap(prep.salesADayToBreakEven(monthlyRent: place.terms.monthlyRent))
        XCTAssertTrue(prep.needsMoreSalesThanThePlaceGets(monthlyRent: place.terms.monthlyRent, salesADay: needed - 1))
        XCTAssertFalse(prep.needsMoreSalesThanThePlaceGets(monthlyRent: place.terms.monthlyRent, salesADay: needed + 1))
    }
}
