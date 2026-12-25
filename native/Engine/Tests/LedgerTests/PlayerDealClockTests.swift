import XCTest
@testable import PlayerMarket

final class PlayerDealClockTests: XCTestCase {
    private let day = 86_400.0

    func testAListingLastsTwentyOneRealDays() {
        XCTAssertEqual(PlayerDealClock.listingDaysLeft(postedAt: 0, now: 0), 21)
        XCTAssertEqual(PlayerDealClock.listingDaysLeft(postedAt: 0, now: 3 * day), 18)
        XCTAssertEqual(PlayerDealClock.listingDaysLeft(postedAt: 0, now: 22 * day), 0)
    }

    func testAnOfferIsAnsweredWithinThreeRealDays() {
        XCTAssertEqual(PlayerDealClock.answerDaysLeft(askedAt: 0, now: 0), 3)
        XCTAssertEqual(PlayerDealClock.answerDaysLeft(askedAt: 0, now: day), 2)
        XCTAssertEqual(PlayerDealClock.answerDaysLeft(askedAt: 0, now: 2.5 * day), 1)
        XCTAssertEqual(PlayerDealClock.answerDaysLeft(askedAt: 0, now: 4 * day), 0)
    }

    func testAClockBehindTheServerNeverAddsDays() {
        XCTAssertEqual(PlayerDealClock.answerDaysLeft(askedAt: day, now: 0), 3)
    }
}
