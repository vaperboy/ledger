import XCTest
import Countries
import Simulation
@testable import Ledger

@MainActor
final class DayResultPlayerTests: XCTestCase {
    func testBeginShowsTheCardAtOnceWithoutZeroFigures() {
        let player = DayResultPlayer()
        player.begin()
        XCTAssertTrue(player.isActive)
        XCTAssertEqual(player.stage, .waiting)
        XCTAssertFalse(player.hasFigures)
    }

    func testSkipClosesTheWaitingCard() {
        let player = DayResultPlayer()
        player.begin()
        player.skip()
        XCTAssertFalse(player.isActive)
    }

    func testTheCoverPicksTheFilmBySeason() {
        XCTAssertEqual(DayCoverSeason.of(month: 0).filmName, "next-day-winter")
        XCTAssertEqual(DayCoverSeason.of(month: 3).filmName, "next-day-spring")
        XCTAssertEqual(DayCoverSeason.of(month: 6).filmName, "next-day-summer")
        XCTAssertEqual(DayCoverSeason.of(month: 9).filmName, "next-day-autumn")
        XCTAssertEqual(DayCoverSeason.of(month: 11).filmName, "next-day-winter")
    }

    func testTabOrderSlidesTowardTheTabsPosition() {
        XCTAssertLessThan(MBTabOrder.shift(of: .build, current: .company), 0)
        XCTAssertGreaterThan(MBTabOrder.shift(of: .custom, current: .company), 0)
        XCTAssertEqual(MBTabOrder.shift(of: .company, current: .company), 0)
    }
}
