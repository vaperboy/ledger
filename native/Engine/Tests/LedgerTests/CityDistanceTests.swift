import XCTest
import GameCore
import Countries
import Property
@testable import Simulation

final class CityDistanceTests: XCTestCase {
    private func town() throws -> (engine: GameEngine, view: CityTownView) {
        let engine = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        let view = try XCTUnwrap(engine.state.cityTownView("UK.\(engine.state.player.cityID)", data: engine.data, engine: engine))
        return (engine, view)
    }

    func testAThousandMapUnitsAreOneSquareOfTwelveMetres() {
        XCTAssertEqual(CityNeighbourhood.metres(units: CityPlan.cell), 12)
        XCTAssertEqual(CityNeighbourhood.metres(units: 50_000), 600)
    }

    func testAShortWalkIsMinutesAndATownCommuteIsNotHours() {
        XCTAssertEqual(CityStaffHomes.minutes(distance: 400), 5)
        XCTAssertLessThanOrEqual(CityStaffHomes.minutes(distance: 600), 8)
        XCTAssertLessThan(CityStaffHomes.minutes(distance: 3_000), 30)
    }

    func testHomeAndShopDistancesReachThePeopleRulesInMetres() throws {
        let (_, view) = try town()
        let work = try XCTUnwrap(view.read.places.map(\.place).first { $0.floorM2 > 0 && $0.kind != .house })
        let house = try XCTUnwrap(view.houses.max { (view.map.distance($0.id, work.id) ?? 0) < (view.map.distance($1.id, work.id) ?? 0) })
        let units = try XCTUnwrap(view.map.distance(house.id, work.id))
        XCTAssertEqual(view.map.metres(house.id, work.id), units * 12 / 1000)
        let school = try XCTUnwrap(view.home(house.id)).surroundings.schoolDistance
        let schools = view.read.places.filter { $0.place.civic == "School" || $0.place.civic == "Nursery" }
        XCTAssertEqual(school, schools.compactMap { view.map.metres(house.id, $0.id) }.min())
    }

    func testHomesWithinFiveMinutesCountsTheHomesAroundAShop() throws {
        let (engine, view) = try town()
        let reach = CityReachRead.minutes * PeopleTuning.bundled.staff.walkPerMinute
        let shops = view.read.places.map(\.place).filter { $0.area == .suburbs && $0.floorM2 > 0 && $0.kind != .house }
        let shop = try XCTUnwrap(shops.first)
        let expected = view.houses.filter { (view.map.distance($0.id, shop.id) ?? .max) * 12 / 1000 <= reach }.count
        let read = try XCTUnwrap(engine.cityReach(placeID: shop.id))
        XCTAssertEqual(read.homes, expected)
        XCTAssertGreaterThan(read.homes, 5)
    }

    func testStaffTravelInOneTownIsMinutes() throws {
        let (engine, view) = try town()
        let works = view.read.places.map(\.place).filter { $0.floorM2 > 0 && $0.kind != .house }.prefix(10)
        for place in works {
            let read = try XCTUnwrap(engine.cityStaffing(placeID: place.id))
            XCTAssertLessThan(read.minutes, 60, place.id)
        }
    }
}
