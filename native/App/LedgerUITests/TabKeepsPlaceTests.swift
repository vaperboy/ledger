import XCTest

final class TabKeepsPlaceTests: TourCase {
    override var extraLaunchArguments: [String] { ["-ui-open", "company:cafe"] }

    func testCompanyPageSurvivesTabSwitch() {
        XCTAssertTrue(app.buttons["back-button"].waitForExistence(timeout: 420))
        app.buttons["tab-Phone"].tap()
        XCTAssertTrue(app.buttons["tab-Phone"].waitForExistence(timeout: 5))
        app.buttons["tab-Home"].tap()
        XCTAssertTrue(app.buttons["back-button"].waitForExistence(timeout: 5))
    }

    func testReselectPopsToRoot() {
        XCTAssertTrue(app.buttons["back-button"].waitForExistence(timeout: 420))
        app.buttons["tab-Home"].tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.buttons["back-button"])
        waitForExpectations(timeout: 5)
    }
}
