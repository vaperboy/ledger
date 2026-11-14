import XCTest
import GameCore
@testable import Simulation

final class DayPacingTests: XCTestCase {
    func testAWeekPlaysAtOnceThenDaysComeEveryFewSeconds() throws {
        var e = try ChainsTests.engine(seed: 5)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let startDay: Int = e.state.week * 7 + e.state.day
        for _ in 0..<DayPacing.burstDays { XCTAssertNotNil(e.playPacedDay(now: t0)) }
        XCTAssertNil(e.playPacedDay(now: t0), "spamming past a week waits")
        XCTAssertEqual(e.state.week * 7 + e.state.day - startDay, DayPacing.burstDays)
        let pace = e.dayPace(now: t0)
        XCTAssertEqual(pace.ready, 0)
        XCTAssertEqual(pace.wait, DayPacing.refillSeconds, accuracy: 0.01)
        XCTAssertNil(e.playPacedDay(now: t0.addingTimeInterval(DayPacing.refillSeconds / 2)))
        XCTAssertNotNil(e.playPacedDay(now: t0.addingTimeInterval(DayPacing.refillSeconds)))
    }

    func testOneMinuteOfTappingPlaysAboutTwoWeeksNotMonths() throws {
        var e = try ChainsTests.engine(seed: 6)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var played = 0
        for tap in 0..<240 {
            if e.playPacedDay(now: t0.addingTimeInterval(Double(tap) * 0.25)) != nil { played += 1 }
        }
        let refilled: Int = Int(60 / DayPacing.refillSeconds)
        XCTAssertTrue((DayPacing.burstDays + refilled - 1...DayPacing.burstDays + refilled).contains(played), "\(played) days in a minute")
    }

    func testARestRefillsNoMoreThanAWeekAndAClockSetBackGivesNothing() throws {
        var e = try ChainsTests.engine(seed: 7)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        for _ in 0..<DayPacing.burstDays { e.playPacedDay(now: t0) }
        XCTAssertEqual(e.dayPace(now: t0.addingTimeInterval(-3_600)).ready, 0, "a clock set back refills nothing")
        XCTAssertEqual(e.dayPace(now: t0.addingTimeInterval(86_400)).ready, DayPacing.burstDays, "a long rest gives one week, not more")
    }
}
