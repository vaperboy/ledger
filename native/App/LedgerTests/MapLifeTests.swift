import XCTest
import GameCore
import Property
import Simulation
@testable import Ledger

@MainActor
final class MapLifeTests: XCTestCase {
    private func city() throws -> (GameEngine, CityMapRead) {
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        return (engine, try XCTUnwrap(engine.cityMap()))
    }

    func testResidentsWalkByDayAndTheCrowdIsCapped() throws {
        let (_, read) = try city()
        let evening = CityMapLife.crowds(read.places, hour: 17).reduce(0) { $0 + $1.walkers }
        let night = CityMapLife.crowds(read.places, hour: 3).reduce(0) { $0 + $1.walkers }
        XCTAssertGreaterThan(evening, night)
        XCTAssertLessThanOrEqual(evening, CityMapLife.mostWalkers)
    }

    func testNothingMovesWhenTheDeviceIsUnderLoad() throws {
        let (engine, read) = try city()
        XCTAssertEqual(CityMapLife.make(engine, places: read.places, hour: 12, quiet: true), CityMapLife())
    }

    func testARenovationStandsOnAFreeHouseInItsDistrict() throws {
        let (_, read) = try city()
        let flip = HomeFlip(id: "a", design: "europe.1", title: "House", countryCode: "UK", district: "Suburbs", condition: 30, price: 1, ceiling: 2,
                            status: "owned", inspected: false, inspectFee: 0, faults: [], extraDue: 0, spent: 0, plans: [])
        let placed = CityFlips.placed([flip], in: read.places)
        let spot = try XCTUnwrap(placed.keys.first)
        let place = try XCTUnwrap(read.place(spot))
        XCTAssertEqual(place.status, .free)
        XCTAssertEqual(place.place.kind, .house)
        XCTAssertEqual(CityFlips.placed([flip], in: read.places).keys.first, spot)
        XCTAssertEqual(PlaceLooks.wear(HomeFlipStage.of(flip)), 1)
    }

    func testAPlaceSaysWhatItIsWorthAndWhoRunsItLongest() throws {
        let (engine, read) = try city()
        let place = try XCTUnwrap(read.places.first { $0.place.floorM2 > 0 })
        XCTAssertTrue(CityPlaceFacts.summary(place, currency: engine.homeCurrency).contains("\(place.place.landM2) m"))
        let records = CityRecordsRead(longestRunning: [.init(trade: "cafe", company: "C", owner: "O", placeID: place.id, since: 0)])
        let lines = CityPlaceFacts.lines(place, records: records, places: read.places, city: "London") { (_: String) -> String in "Café" }
        XCTAssertTrue(lines.contains { $0.hasPrefix("The longest running café in London") })
    }
}
