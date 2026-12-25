import XCTest
import GameCore
import Property
import Simulation
@testable import Ledger

@MainActor
final class CityMapMenuTests: XCTestCase {
    private func read() throws -> (engine: GameEngine, read: CityMapRead) {
        let engine = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 4242)
        return (engine, try XCTUnwrap(engine.cityMap()))
    }

    func testTheListShowsTheCheapestFirstAndKeepsYoursApart() throws {
        var city = try read().read
        city.places[0].status = .mine
        let list = CityListRead.of(city.places)
        XCTAssertEqual(list.mine.map(\.id), [city.places[0].id])
        XCTAssertFalse(list.rent.isEmpty)
        XCTAssertFalse(list.buy.isEmpty)
        XCTAssertEqual(list.rent.map(\.asked), list.rent.map(\.asked).sorted())
        XCTAssertEqual(list.buy.map(\.asked), list.buy.map(\.asked).sorted())
        XCTAssertTrue(Set(list.rent.map(\.id)).isDisjoint(with: list.buy.map(\.id)))
    }

    func testTheSheetCountsMatchTheList() throws {
        let places = try read().read.places
        let ask = CityAskRead.of(places, jobs: 3, vans: 4)
        let list = CityListRead.of(places)
        XCTAssertEqual(ask.rent, list.rent.count)
        XCTAssertEqual(ask.buy, list.buy.count)
        XCTAssertEqual(ask.jobs, 3)
        XCTAssertEqual(ask.vans, 4)
    }

    func testAStreetIsFoundByItsName() throws {
        let places = try read().read.places
        let wanted = try XCTUnwrap(places.first)
        let found = CityAskRead.found(places, query: wanted.place.address, names: [:])
        XCTAssertTrue(found.contains { $0.id == wanted.id })
        XCTAssertTrue(CityAskRead.found(places, query: "  ", names: [:]).isEmpty)
    }

    func testMyPlacesSaysWhenYouOwnNothingAndAlwaysKeepsMyHome() throws {
        let found = try read()
        let mine = CityMyPlacesRead.of(found.engine, read: found.read)
        XCTAssertTrue(mine.rows.contains { $0.kind == .home })
        if mine.places == 0 { XCTAssertTrue(mine.summary.hasPrefix("You own no property yet.")) }
    }

    func testMoreSaysHowMuchOfTheCityIsTaken() {
        XCTAssertEqual(CityMoreRead(places: 3600, taken: 2412).headline, "Two of three places are taken")
        XCTAssertEqual(CityMoreRead(places: 3600, taken: 2412).free, 1188)
        XCTAssertEqual(CityMoreRead(places: 100, taken: 49).headline, "Half of the places are taken")
    }
}
