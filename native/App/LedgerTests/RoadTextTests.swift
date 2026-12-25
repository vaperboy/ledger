import XCTest
@testable import Ledger

final class RoadTextTests: XCTestCase {
    func testAStreetNameLosesItsAreaNumber() {
        XCTAssertEqual(RoadText.street("2:King Road"), "King Road")
    }

    func testTheChanceAndTheThreeOutcomesAddUp() {
        XCTAssertEqual(RoadText.chance(more: 40, moved: 20), "6 in 10")
        XCTAssertEqual(RoadText.lose(more: 40, moved: 20), 40)
    }

    func testOneRealDayIsOneGameWeek() {
        let now = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(RoadText.days(until: 4 * 86_400, now: now), 4)
        XCTAssertEqual(RoadText.days(until: -10, now: now), 0)
        XCTAssertEqual(RoadText.realDays(1), "1 real day")
        XCTAssertEqual(RoadText.wait(until: 4 * 86_400, now: now), "4 real days")
        XCTAssertEqual(RoadText.wait(until: -10, now: now), "1 real day")
    }
}
