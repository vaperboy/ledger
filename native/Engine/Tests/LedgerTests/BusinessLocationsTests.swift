import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class BusinessLocationsTests: XCTestCase {
    private func threeLocations() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.chain))) }
        ScenarioTests.hire(&e, id, role: "barista")
        ScenarioTests.hire(&e, id, role: "barista")
        var opened = 0
        for city in e.homeCountry.cities.map({ $0.id }) where opened < 2 {
            guard let listing = e.locationListings(companyID: id, cityID: city).first else { continue }
            if e.openLocation(companyID: id, cityID: city, listing: listing) == .ok { opened += 1 }
        }
        XCTAssertEqual(opened, 2)
        return (e, id)
    }

    func testOneBusinessHoldsThreeLocationsAndCapacitySumsPerBuilding() throws {
        let (e, id) = try threeLocations()
        let lines = e.locationLines(companyID: id)
        XCTAssertEqual(lines.count, 3)
        XCTAssertTrue(lines[0].isFlagship)
        XCTAssertEqual(e.state.companies.filter { $0.id == id }.count, 1)
        XCTAssertEqual(e.state.totalSquareMetres(ofBusiness: id), lines.map(\.squareMetres).reduce(0, +), accuracy: 0.001)
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        let space = CapacityModel.compute(co, bd, World(state: e.state, data: e.data)).parts.first { $0.kind == .space }
        XCTAssertEqual(space?.have ?? 0, lines.map(\.squareMetres).reduce(0, +), accuracy: 0.001)
    }

    func testStaffAreAssignedPerLocationBuilding() throws {
        var (e, id) = try threeLocations()
        let lines = e.locationLines(companyID: id)
        let staff = e.state.staff(ofBusiness: id)
        XCTAssertGreaterThanOrEqual(staff.count, 2)
        e.assignStaff(companyID: id, personID: staff[0].id, to: lines[1].building)
        e.assignStaff(companyID: id, personID: staff[1].id, to: lines[2].building)
        let after = e.locationLines(companyID: id)
        XCTAssertEqual(after[1].staffCount, 1)
        XCTAssertEqual(after[2].staffCount, 1)
        XCTAssertEqual(e.state.staff(ofBusiness: id, atBuilding: lines[1].building).first?.id, staff[0].id)
    }

    func testClosingOneLocationKeepsTheBusinessAndReleasesItsStaff() throws {
        var (e, id) = try threeLocations()
        let lines = e.locationLines(companyID: id)
        let person = try XCTUnwrap(e.state.staff(ofBusiness: id).first).id
        e.assignStaff(companyID: id, personID: person, to: lines[2].building)
        if case .failure(let refusal) = e.closeLocation(companyID: id, building: lines[2].building) { XCTFail("\(refusal)") }
        XCTAssertNotNil(e.state.company(id))
        XCTAssertEqual(e.locationLines(companyID: id).count, 2)
        XCTAssertEqual(e.state.staff(ofBusiness: id, atBuilding: lines[2].building).count, 0)
        XCTAssertTrue(e.state.staff(ofBusiness: id).contains { $0.id == person })
        XCTAssertEqual(e.state.totalSquareMetres(ofBusiness: id), lines[0].squareMetres + lines[1].squareMetres, accuracy: 0.001)
    }

    func testTheLastLocationCannotBeClosed() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        let only = try XCTUnwrap(e.locationLines(companyID: id).first)
        guard case .failure(let refusal) = e.closeLocation(companyID: id, building: only.building) else { return XCTFail("closed the last location") }
        XCTAssertEqual(refusal, .lastLocation)
    }
}
