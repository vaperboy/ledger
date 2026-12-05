import XCTest

final class FilmTests7CD: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    func launch(_ extra: [String]) {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments + extra
        app.launch()
        let deadline = Date().addingTimeInterval(420)
        while Date() < deadline {
            if app.buttons["next-day"].exists || app.staticTexts["Net worth"].exists || app.otherElements["popup-card"].exists { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("Home not shown")
    }

    func testF7CD01_DividendSplit() {
        launch(["-showcase", "-ui-calm", "-ui-slow", "4", "-ui-open", "galleryEmpire:board-dividend"])
        let play = app.buttons["Play"]
        if play.waitForExistence(timeout: 10) { play.tap() }
        Thread.sleep(forTimeInterval: 6)
    }

    func testF7CD02_Owners() {
        launch(["-showcase", "-showcase-empire", "-ui-calm", "-ui-slow", "1", "-ui-open", "entity:trade:bakery:money"])
        Thread.sleep(forTimeInterval: 3)
    }
}
