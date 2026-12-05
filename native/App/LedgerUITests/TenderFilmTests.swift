import XCTest

final class TenderFilmTests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    func launch(_ extra: [String]) {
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

    func url(_ s: String) {
        app.open(URL(string: "ledger://test/" + s)!)
        let open = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        if open.waitForExistence(timeout: 2) { open.tap() }
    }

    func hold(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
        XCTAssertEqual(app.state, .runningForeground, "the app left the foreground or crashed")
    }

    func testP40_TenderBid() {
        launch(["-showcase-trades", "construction,realdev,cleaning"])
        url("event?name=week")
        hold(3)
        url("open?route=company:cleaning:customers")
        hold(1.5)
        app.buttons["contracts-tenders"].tap()
        let open = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tender-bid-open-'")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()
        hold(4)
        let track = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Pay talk'")).firstMatch
        XCTAssertTrue(track.waitForExistence(timeout: 10))
        let start = track.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: -60, dy: 0)))
        let send = app.buttons["chat-answer-0"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        send.press(forDuration: 1.2)
        hold(3)
    }
}
