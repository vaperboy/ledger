import XCTest
import Businesses
@testable import Ledger

@MainActor
final class ClubPageTests: XCTestCase {
    private func fixture(weeksAway: Int, opponentPosition: Int) -> FootballModel.Fixture {
        FootballModel.Fixture(opponent: "North End", home: true, weeksAway: weeksAway, opponentPosition: opponentPosition)
    }

    func testTheHeadlineNamesThePlaceAndTheNextMatch() {
        XCTAssertEqual(ClubSummary.headline(position: 3, played: 8, next: fixture(weeksAway: 0, opponentPosition: 1)), "Third, and this week matters")
        XCTAssertEqual(ClubSummary.headline(position: 3, played: 8, next: fixture(weeksAway: 1, opponentPosition: 12)), "Third, with a match next week")
        XCTAssertEqual(ClubSummary.headline(position: 12, played: 8, next: fixture(weeksAway: 4, opponentPosition: 2)), "12th, 4 weeks to the next match")
        XCTAssertEqual(ClubSummary.headline(position: 5, played: 0, next: fixture(weeksAway: 4, opponentPosition: 2)), "A new season begins")
        XCTAssertEqual(ClubSummary.headline(position: 1, played: 30, next: nil), "First, and the season is over")
    }

    func testPlacesPastTenUseNumbers() {
        XCTAssertEqual(ClubSummary.place(10), "Tenth")
        XCTAssertEqual(ClubSummary.place(11), "11th")
        XCTAssertEqual(ClubSummary.place(21), "21st")
    }
}
