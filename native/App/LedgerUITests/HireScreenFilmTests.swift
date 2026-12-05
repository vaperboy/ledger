import XCTest

final class HireScreenFilmTests: XCTestCase {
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

    func testP12_HireAgency() {
        launch([])
        url("open?route=hire:cafe")
        hold(1.5)
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'hire-role-'")).firstMatch.tap()
        app.buttons["Agency"].firstMatch.tap()
        app.buttons["hire-engage-agency"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pay'")).firstMatch.tap()
        hold(3)
    }
}
