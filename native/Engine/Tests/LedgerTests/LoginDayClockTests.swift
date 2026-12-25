import XCTest
import Foundation
@testable import Simulation

final class LoginDayClockTests: XCTestCase {
    private func date(_ text: String) throws -> Date { try XCTUnwrap(ISO8601DateFormatter().date(from: text)) }

    private func day(_ text: String, serverBacked: Bool) throws -> Int {
        let oslo = try XCTUnwrap(TimeZone(identifier: "Europe/Oslo"))
        return LoginStreakRules.today(serverBacked: serverBacked, zone: oslo, local: try date(text))
    }

    func testAnOnlineRewardDayTurnsWhenTheServerDayTurns() throws {
        TrustedClock.reset()
        let marked = LoginStreak(count: 3, best: 3, lastDay: try day("2026-12-24T23:30:00Z", serverBacked: true))
        XCTAssertFalse(LoginStreakRules.openedToday(marked, today: try day("2026-12-25T01:05:00Z", serverBacked: true)))
    }

    func testAnOfflineRewardDayStillFollowsThePhone() throws {
        TrustedClock.reset()
        let marked = LoginStreak(count: 3, best: 3, lastDay: try day("2026-12-24T23:30:00Z", serverBacked: false))
        XCTAssertTrue(LoginStreakRules.openedToday(marked, today: try day("2026-12-25T01:05:00Z", serverBacked: false)))
    }
}

final class RaceWeeksTests: XCTestCase {
    func testOneStrongWeekIsNotAWholeAverage() {
        XCTAssertEqual(FriendRace.raceAverage(0.2, weeks: 1), 0.05, accuracy: 1e-9)
        XCTAssertEqual(FriendRace.raceAverage(0.5, weeks: 10), 0.05, accuracy: 1e-9)
    }
}
