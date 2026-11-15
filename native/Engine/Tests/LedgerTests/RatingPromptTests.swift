import XCTest
@testable import Simulation

final class RatingPromptTests: XCTestCase {
    private func due(week: Int = 0, day: Int, over: Bool = false, last: String? = nil) -> Bool {
        RatingPrompt.isDue(week: week, day: day, gameOver: over, version: "1.2", lastAskedVersion: last)
    }

    func testNotDueBeforeThirdCompletedDay() {
        XCTAssertFalse(due(day: 0))
        XCTAssertFalse(due(day: 2))
    }

    func testDueOnThirdDayAndAcrossWeeks() {
        XCTAssertTrue(due(day: 3))
        XCTAssertTrue(due(week: 2, day: 1))
    }

    func testNeverAfterLoss() { XCTAssertFalse(due(day: 5, over: true)) }

    func testOncePerVersion() {
        XCTAssertFalse(due(day: 5, last: "1.2"))
        XCTAssertTrue(due(day: 5, last: "1.1"))
    }
}
