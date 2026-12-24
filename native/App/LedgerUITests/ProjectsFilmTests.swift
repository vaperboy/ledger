import XCTest

final class ProjectsFilmTests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String]) {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments + ["-ui-calm"] + extra
        app.launch()
        let deadline = Date().addingTimeInterval(420)
        while Date() < deadline {
            if app.buttons["next-day"].exists || app.staticTexts["Net worth"].exists || app.otherElements["popup-card"].exists { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("Home not shown")
    }

    private func url(_ s: String) {
        app.open(URL(string: "ledger://test/" + s)!)
        let open = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        if open.waitForExistence(timeout: 2) { open.tap() }
    }

    private func hold(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
        XCTAssertEqual(app.state, .runningForeground, "the app left the foreground or crashed")
    }

    func testP50_Milestones() {
        launch(["-showcase-trades", "construction,realdev,cleaning"])
        url("event?name=week")
        hold(3)
        url("open?route=group")
        hold(1.5)
        app.buttons["Active"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'project-active-'")).firstMatch.tap()
        hold(0)
    }

    func testP51_JobBid() {
        launch(["-showcase-trades", "construction,realdev,cleaning"])
        url("event?name=week")
        hold(3)
        url("open?route=company:construction:projects")
        hold(1.5)
        app.buttons["project-tab-bids"].tap()
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tender-bid-open-'")).firstMatch.tap()
        hold(4)
        app.buttons["tender-send"].tapConfirming(app)
    }
}
