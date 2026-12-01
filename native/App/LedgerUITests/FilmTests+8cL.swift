import XCTest

extension FilmTests {
    func openRivalProfile() {
        launch(["-ui-signed-in", "-ui-open", "app:rankings"])
        hold(2)
        let row = app.scrollViews.buttons.element(boundBy: 0)
        if row.waitForExistence(timeout: 10) { row.tap() }
    }

    func testF8cL1_Profile() {
        openRivalProfile()
        hold(5)
    }

    func testF8cL2_Report() {
        openRivalProfile()
        let report = app.buttons["Report"]
        if report.waitForExistence(timeout: 10) { report.tap() }
        hold(1)
        let chip = app.buttons["Spam"]
        if chip.waitForExistence(timeout: 5) { chip.tap() }
        hold(3)
    }
}
