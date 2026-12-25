import XCTest
@testable import Ledger

final class LandmarkWordsTests: XCTestCase {
    func testLandmarkWaitsAreRealDays() {
        XCTAssertEqual(LandmarkWords.upkeepEvery, "Upkeep every 4 real days")
        XCTAssertEqual(LandmarkWords.opensIn(1), "Stage by stage. Opens in about 1 real day.")
        XCTAssertEqual(LandmarkWords.opensIn(3), "Stage by stage. Opens in about 3 real days.")
    }

    func testAnEventDayBoostNamesTheRealDay() {
        XCTAssertTrue(EventWords.boost("2027-01-09").contains("every day you play on "))
    }
}
