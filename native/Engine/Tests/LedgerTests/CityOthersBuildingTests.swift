import XCTest
import GameCore
import Property
@testable import Simulation

final class CityOthersBuildingTests: XCTestCase {
    func testAnotherPlayersRebuiltAndJoinedBuildingShowsOnTheMap() throws {
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        let read = try XCTUnwrap(engine.cityMap())
        let free = read.places.filter { $0.status == .free && $0.place.floors > 0 }
        let first = try XCTUnwrap(free.first), second = try XCTUnwrap(free.dropFirst().first)
        let holder = CityHolder(placeID: first.id, name: "A player", mine: false, tenure: .own, trade: "cafe",
                                floors: first.place.floors + 2, floorM2: first.place.floorM2 + 120, joined: second.id, look: ["wall": "wall.red"])
        let shown = try XCTUnwrap(engine.cityMap(holders: [holder]))
        XCTAssertEqual(shown.place(first.id)?.place.floors, first.place.floors + 2)
        XCTAssertEqual(shown.place(first.id)?.place.floorM2, first.place.floorM2 + 120)
        XCTAssertEqual(shown.place(first.id)?.holder?.look, ["wall": "wall.red"])
        XCTAssertEqual(shown.place(second.id)?.status, .taken)
        XCTAssertNil(shown.place(second.id)?.holder?.look)
        XCTAssertTrue(engine.cityLookShares(in: shown).isEmpty)
    }

    func testAHeldPlaceWhoseLookTheServerDoesNotKnowIsNotSentWhenItHasNone() throws {
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        let read = try XCTUnwrap(engine.cityMap())
        let free = try XCTUnwrap(read.places.first { $0.status == .free })
        let mine = CityHolder(placeID: free.id, name: "Tester", mine: true, tenure: .own, look: ["wall": "wall.red"])
        let shown = try XCTUnwrap(engine.cityMap(holders: [mine]))
        XCTAssertEqual(engine.cityLookShares(in: shown), [free.id: [:]])
    }
}
