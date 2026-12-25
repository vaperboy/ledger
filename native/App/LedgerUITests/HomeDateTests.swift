import XCTest

final class HomeDateTests: XCTestCase {
    func testTheHomeDateMovesOnAfterEachDayReport() {
        let app = XCUIApplication()
        app.launchArguments = ["-showcase", "-showcase-rich", "-showcase-board", "-showcase-gold", "-showcase-level", "30", "-showcase-unlock-all", "-ui-calm"]
        app.launch()
        let next = app.buttons["next-day"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 60))
        let profile = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'level '")).firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 30))
        for day in 1...2 {
            let before = profile.label
            next.tap()
            let report = app.buttons["report-continue"].firstMatch
            XCTAssertTrue(report.waitForExistence(timeout: 30))
            report.tap()
            clearAlerts(app)
            let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", before), object: profile)
            XCTAssertEqual(XCTWaiter().wait(for: [moved], timeout: 10), .completed, "Home still reads \(before) after day \(day)")
        }
    }

    private func clearAlerts(_ app: XCUIApplication) {
        let ids = ["alarm-choice-0", "confirm-go", "moment-continue", "alert-continue", "popup-close"]
        for _ in 0..<12 {
            guard let id = ids.first(where: { app.buttons[$0].firstMatch.waitForExistence(timeout: 1) && app.buttons[$0].firstMatch.isHittable }) else { return }
            app.buttons[id].firstMatch.tap()
        }
    }
}
