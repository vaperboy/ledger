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

    func testOneBusinessHoldsThreeLocationsAndEachStoreKeepsItsOwnSpace() throws {
        let (e, id) = try threeLocations()
        let lines = e.locationLines(companyID: id)
        XCTAssertEqual(lines.count, 3)
        XCTAssertTrue(lines[0].isFlagship)
        XCTAssertEqual(e.state.companies.filter { $0.id == id }.count, 1)
        XCTAssertEqual(e.state.totalSquareMetres(ofBusiness: id), lines.map(\.squareMetres).reduce(0, +), accuracy: 0.001)
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        let space = CapacityModel.compute(co, bd, World(state: e.state, data: e.data)).parts.first { $0.kind == .space }
        XCTAssertEqual(space?.have ?? 0, lines[0].squareMetres, accuracy: 0.001)
    }

    func testClosingOneLocationKeepsTheBusinessAndItsStaff() throws {
        var (e, id) = try threeLocations()
        let lines = e.locationLines(companyID: id)
        let person = try XCTUnwrap(e.state.staff(ofBusiness: id).first).id
        if case .failure(let refusal) = e.closeLocation(companyID: id, building: lines[2].building) { XCTFail("\(refusal)") }
        XCTAssertNotNil(e.state.company(id))
        XCTAssertEqual(e.locationLines(companyID: id).count, 2)
        XCTAssertTrue(e.state.staff(ofBusiness: id).contains { $0.id == person })
        XCTAssertEqual(e.state.totalSquareMetres(ofBusiness: id), lines[0].squareMetres + lines[1].squareMetres, accuracy: 0.001)
    }

    func testEveryPlaceHasItsOwnProfitAndTheyAddUpToTheCompany() throws {
        XCTAssertEqual(PlaceFigures.split(profit: 1000, places: [(weight: 3, rent: 100), (weight: 1, rent: 100)]), [800, 200])
        XCTAssertEqual(PlaceFigures.split(profit: -500, places: [(weight: 1, rent: 0), (weight: 0, rent: 300)]).reduce(0, +), -500, accuracy: 0.001)
        var (e, id) = try threeLocations()
        for _ in 0..<70 { _ = e.nextDay() }
        let profit = try XCTUnwrap(e.state.company(id)?.activityHistory.last?.profit)
        let figures = e.placeFigures(companyID: id)
        XCTAssertEqual(figures.count, e.locationLines(companyID: id).count)
        XCTAssertEqual(figures.values.compactMap(\.profit).reduce(0, +), profit, accuracy: 0.01)
    }

    func testAVenueSaysHowManySeatsAndANewPlaceHowReadyItIs() throws {
        let (e, id) = try threeLocations()
        let lines = e.locationLines(companyID: id)
        let figures = e.placeFigures(companyID: id)
        for line in lines { XCTAssertEqual(figures[line.id]?.seats, Int((line.squareMetres * 0.5 / 1.5).rounded(.down))) }
        XCTAssertEqual(figures[lines[0].id]?.ready, 3)
        for line in lines.dropFirst() where line.status != .trading {
            XCTAssertLessThan(try XCTUnwrap(figures[line.id]).ready, 3)
        }
    }

    func testTheLastLocationCannotBeClosed() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        let only = try XCTUnwrap(e.locationLines(companyID: id).first)
        guard case .failure(let refusal) = e.closeLocation(companyID: id, building: only.building) else { return XCTFail("closed the last location") }
        XCTAssertEqual(refusal, .lastLocation)
    }
}
