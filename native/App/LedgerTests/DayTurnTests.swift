import XCTest
@testable import Ledger

@MainActor
final class DayTurnTests: XCTestCase {
    private func makeStore() -> GameStore {
        let s = GameStore()
        s.newGame(name: "Turn", countryCode: "UK")
        return s
    }

    func testNextDayStartsTheTurn() {
        let s = makeStore()
        s.nextDay()
        XCTAssertTrue(s.isDayTurning)
        XCTAssertEqual(s.dayTurn.phase, .dusk)
    }

    func testActRefusedWhileComputing() {
        let s = makeStore()
        s.nextDay()
        let result: Int? = s.act { (e: inout GameEngine) -> Int in 1 }
        XCTAssertNil(result)
    }

    func testSkipBeforeGateDoesNothing() {
        let s = makeStore()
        s.nextDay()
        s.skipDayTurn()
        XCTAssertNotEqual(s.dayTurn.phase, .idle)
    }

    func testTurnEnds() async {
        let s = makeStore()
        let before: Int = s.engine?.state.day ?? 0
        s.nextDay()
        let deadline = Date().addingTimeInterval(3)
        while s.isDayTurning && Date() < deadline { try? await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertFalse(s.isDayTurning)
        XCTAssertNotEqual(s.engine?.state.day, before)
        XCTAssertFalse(s.events.isHolding)
    }
}
