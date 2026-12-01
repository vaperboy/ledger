import XCTest

final class FilmTests7CJ: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    func launch(_ extra: [String]) {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments + ["-ui-calm"] + extra
        app.launch()
        Thread.sleep(forTimeInterval: 3)
    }

    func testF7CJ01_StartupCard() {
        launch(["-ui-slow", "4", "-ui-open", "galleryEmpire:startup-card"])
        let play = app.buttons["Play"]
        XCTAssertTrue(play.waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1)
        play.tap()
        Thread.sleep(forTimeInterval: 4)
    }

    func testF7CJ02_YoursTab() {
        launch(["-ui-slow", "1", "-showcase-level", "25", "-ui-open", "startups:yours"])
        Thread.sleep(forTimeInterval: 3)
    }

    func testF7CJ03_FoundSheet() {
        launch(["-ui-slow", "1", "-showcase-level", "25", "-ui-open", "startups:yours"])
        let found = app.buttons["Open a startup"]
        XCTAssertTrue(found.waitForExistence(timeout: 60))
        found.tap()
        let sectors = app.scrollViews.firstMatch.buttons
        XCTAssertTrue(sectors.firstMatch.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        if sectors.count > 2 {
            sectors.element(boundBy: 1).tap()
            Thread.sleep(forTimeInterval: 1)
            sectors.element(boundBy: 2).tap()
        }
        Thread.sleep(forTimeInterval: 2)
    }
}
