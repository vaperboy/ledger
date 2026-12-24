import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class StoreTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.chain))) }
        return (e, id)
    }

    private func demandAndCapacity(_ e: GameEngine, _ id: Int) throws -> (demand: Double, capacity: Double, chain: Int) {
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        let w = World(state: e.state, data: e.data)
        return (DemandModel.compute(co, bd, w).customers, CapacityModel.compute(co, bd, w).capacity, Competition.chainOutlets(co, w))
    }

    private func openSecond(_ e: inout GameEngine, _ id: Int) throws -> BusinessLocations.Line {
        let city = e.homeCountry.cities[1].id
        let listing = try XCTUnwrap(e.locationListings(companyID: id, cityID: city).first)
        XCTAssertEqual(e.openLocation(companyID: id, cityID: city, listing: listing), .ok)
        return try XCTUnwrap(e.locationLines(companyID: id).first { !$0.isFlagship })
    }

    private func finishFitOut(_ e: inout GameEngine, _ id: Int) throws {
        var weeks = 0
        while case .fittingOut = try XCTUnwrap(e.locationLines(companyID: id).first { !$0.isFlagship }).status, weeks < 20 {
            ScenarioTests.play(&e, days: 7)
            weeks += 1
        }
        XCTAssertGreaterThan(weeks, 0)
    }

    private func staffAndEquip(_ e: inout GameEngine, _ id: Int) throws {
        let bd = try XCTUnwrap(e.data.catalog["cafe"])
        for spec in bd.standardStaff { for _ in 0..<Int((spec.count * 3).rounded(.up)) { ScenarioTests.hire(&e, id, role: spec.role) } }
        for item in bd.equipment where item.vehicleModels == nil && (item.isRequired || item.limitsCapacity) {
            _ = e.buyEquipmentItem(companyID: id, equipmentID: item.id, quantity: Int(max(1, item.standardCount.rounded(.up))) * 3)
        }
    }

    func testSigningASiteRaisesNothing() throws {
        var (e, id) = try cafe()
        let before = try demandAndCapacity(e, id)
        let line = try openSecond(&e, id)
        guard case .fittingOut(let weeks) = line.status else { return XCTFail("\(line.status)") }
        XCTAssertGreaterThan(weeks, 0)
        let after = try demandAndCapacity(e, id)
        XCTAssertEqual(after.demand, before.demand, accuracy: before.demand * 0.001)
        XCTAssertEqual(after.capacity, before.capacity, accuracy: before.capacity * 0.001)
        XCTAssertEqual(after.chain, before.chain)
    }

    func testAFittedStoreWithoutItsOwnTeamSellsNothingAndSaysWhy() throws {
        var (e, id) = try cafe()
        _ = try openSecond(&e, id)
        try finishFitOut(&e, id)
        ScenarioTests.play(&e, days: 7)
        let line = try XCTUnwrap(e.locationLines(companyID: id).first { !$0.isFlagship })
        switch line.status {
        case .noStaff, .noEquipment: break
        default: XCTFail("\(line.status)")
        }
        XCTAssertTrue(e.state.messages.contains { $0.title.contains("sells nothing") })
    }

    func testStaffAndEquipmentOpenTheStore() throws {
        var (e, id) = try cafe()
        _ = try openSecond(&e, id)
        try finishFitOut(&e, id)
        let shut = try demandAndCapacity(e, id)
        try staffAndEquip(&e, id)
        let line = try XCTUnwrap(e.locationLines(companyID: id).first { !$0.isFlagship })
        XCTAssertEqual(line.status, .trading)
        let open = try demandAndCapacity(e, id)
        XCTAssertGreaterThan(open.demand, shut.demand)
        XCTAssertEqual(open.chain, shut.chain + 1)
    }

    func testMovingKeepsTradingInTheOldPlaceUntilTheNewOneIsReady() throws {
        var (e, id) = try cafe()
        ScenarioTests.play(&e, days: 14)
        XCTAssertEqual(e.state.company(id)?.status, .open)
        let old = e.state.premises(ofBusiness: id)
        let listing = try XCTUnwrap(e.locationListings(companyID: id, cityID: e.state.company(id)?.cityID ?? "").first { $0.building != old.building })
        XCTAssertEqual(e.takePremises(companyID: id, listing: listing), .ok)
        XCTAssertEqual(e.state.premises(ofBusiness: id).building, old.building)
        XCTAssertTrue(Stores.isMoving(e.state, businessID: id))
        XCTAssertEqual(e.takePremises(companyID: id, listing: listing), .bad)
        ScenarioTests.play(&e, days: 7 * 12)
        XCTAssertEqual(e.state.premises(ofBusiness: id).building, listing.building)
        XCTAssertFalse(Stores.isMoving(e.state, businessID: id))
        XCTAssertEqual(e.locationLines(companyID: id).count, 1)
    }

    func testClosingTheFirstStoreMakesTheSecondTheHome() throws {
        var (e, id) = try cafe()
        _ = try openSecond(&e, id)
        let first = try XCTUnwrap(e.locationLines(companyID: id).first { $0.isFlagship })
        if case .failure(let why) = e.closeLocation(companyID: id, building: first.building) { XCTFail("\(why)") }
        let left = try XCTUnwrap(e.locationLines(companyID: id).first)
        XCTAssertTrue(left.isFlagship)
        XCTAssertEqual(left.status, .trading)
    }
}
