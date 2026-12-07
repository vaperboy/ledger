import XCTest

final class TabKeepsPlaceTests: TourCase {
    func testCompanyPageHidesTabBarAndKeepsNextDay() {
        XCTAssertTrue(waitForHome())
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        XCTAssertTrue(app.buttons["back-button"].waitForExistence(timeout: 10))
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.buttons["tab-Phone"])
        waitForExpectations(timeout: 5)
        XCTAssertTrue(app.buttons["next-day"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["area-company"].exists)
        app.buttons["back-button"].firstMatch.tap()
        XCTAssertTrue(app.buttons["tab-Phone"].waitForExistence(timeout: 5))
    }

    func testPhoneAppHidesTabBarUntilBack() {
        XCTAssertTrue(waitForHome())
        app.buttons["tab-Phone"].tap()
        let bank = app.buttons["phone-app-Bank"]
        XCTAssertTrue(bank.waitForExistence(timeout: 10))
        bank.tap()
        XCTAssertTrue(app.buttons["back-button"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["tab-Home"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["area-finance"].exists)
        XCTAssertTrue(app.scrollViews.firstMatch.waitForExistence(timeout: 5))
        let bottom: CGFloat = app.scrollViews.allElementsBoundByIndex.map { (v: XCUIElement) -> CGFloat in v.frame.maxY }.max() ?? 0
        XCTAssertGreaterThan(bottom, app.windows.firstMatch.frame.maxY - 40, "the pushed page stops above the screen bottom")
        app.buttons["back-button"].firstMatch.tap()
        XCTAssertTrue(app.buttons["tab-Home"].waitForExistence(timeout: 5))
    }
}
