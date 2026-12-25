import XCTest

final class AlarmConfirmTests: XCTestCase {
    func testAChoiceOnAnAlarmCanBeConfirmed() {
        let app = XCUIApplication()
        app.launchArguments = ["-showcase", "-showcase-rich", "-showcase-board", "-showcase-gold", "-showcase-level", "30", "-showcase-unlock-all", "-ui-calm"]
        app.launch()
        let next = app.buttons["next-day"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 60))
        next.tap()
        let report = app.buttons["report-continue"].firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 30))
        report.tap()
        let choice = app.buttons["alarm-choice-0"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 30))
        choice.tap()
        let confirm = app.buttons["confirm-go"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(confirm.isHittable)
        confirm.tap()
        XCTAssertTrue(choice.waitForNonExistence(timeout: 15))
    }
}
