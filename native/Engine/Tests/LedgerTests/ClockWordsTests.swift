import XCTest
import GameCore

final class ClockWordsTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!

    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    func testRealWaitsAreDaysHoursOrMinutes() {
        XCTAssertEqual(RealTimeWords.wait(30), "under a minute")
        XCTAssertEqual(RealTimeWords.wait(12 * 60), "12 m")
        XCTAssertEqual(RealTimeWords.wait(5 * 3_600), "5 h")
        XCTAssertEqual(RealTimeWords.wait(5 * 3_600 + 12 * 60), "5 h 12 m")
        XCTAssertEqual(RealTimeWords.wait(30 * 3_600), "30 h")
        XCTAssertEqual(RealTimeWords.wait(4 * 86_400 + 3_600), "4 real days")
        XCTAssertEqual(RealTimeWords.wait(28 * 86_400), "28 real days")
        XCTAssertEqual(RealTimeWords.days(1), "1 real day")
        XCTAssertEqual(RealTimeWords.daysLeft(3), "3 real days left")
    }

    func testAMomentIsAWeekdayAndATime() {
        let now = date("2026-12-25T12:00:00Z")
        XCTAssertEqual(RealTimeWords.when(date("2026-12-25T21:40:00Z"), now: now, timeZone: utc), "Fri 21:40")
        XCTAssertEqual(RealTimeWords.when(date("2026-12-26T09:05:00Z"), now: now, timeZone: utc), "Sat 09:05")
        XCTAssertEqual(RealTimeWords.when(date("2026-12-24T09:05:00Z"), now: now, timeZone: utc), "Thu 09:05")
        XCTAssertEqual(RealTimeWords.when(date("2027-01-09T10:00:00Z"), now: now, timeZone: utc), "Sat 9 Jan 10:00")
        XCTAssertEqual(RealTimeWords.day(date("2027-01-09T10:00:00Z"), timeZone: utc), "Sat 9 Jan")
    }

    func testRealTimeNeverSaysWeekMonthOrTomorrow() {
        let now = date("2026-12-25T12:00:00Z")
        for hours in [0, 1, 20, 30, 24 * 7, 24 * 28, 24 * 120] {
            let at = now.addingTimeInterval(Double(hours) * 3_600)
            for text in [RealTimeWords.wait(Double(hours) * 3_600), RealTimeWords.when(at, now: now, timeZone: utc)] {
                for word in ["week", "month", "today", "tomorrow", "yesterday"] {
                    XCTAssertFalse(text.lowercased().contains(word), text)
                }
            }
        }
    }

    func testGameDaysSayTheyAreYours() {
        XCTAssertEqual(GameDaysWords.after(0), "at once")
        XCTAssertEqual(GameDaysWords.after(1), "on your next day")
        XCTAssertEqual(GameDaysWords.after(3), "after 3 of your days")
        XCTAssertEqual(GameDaysWords.count(3), "3 of your days")
    }
}
