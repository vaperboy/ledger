import XCTest

final class TabKeepsPlaceTests: TourCase {
    func testCompanyPageSurvivesTabSwitch() {
        XCTAssertTrue(waitForHome())
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        XCTAssertTrue(app.buttons["back-button"].waitForExistence(timeout: 10))
        app.buttons["tab-Phone"].tap()
        XCTAssertTrue(app.buttons["tab-Phone"].waitForExistence(timeout: 5))
        app.buttons["tab-Home"].tap()
        XCTAssertTrue(app.buttons["back-button"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["next-day"].exists)
    }

    func testReselectPopsToRoot() {
        XCTAssertTrue(waitForHome())
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        XCTAssertTrue(app.buttons["back-button"].waitForExistence(timeout: 10))
        app.buttons["tab-Home"].tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.buttons["back-button"])
        waitForExpectations(timeout: 5)
    }
}
