import XCTest

final class FilmTests7CB: XCTestCase {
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

    func hold(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
        XCTAssertEqual(app.state, .runningForeground, "the app left the foreground or crashed")
    }

    func testF7CB01_BoardVote() {
        launch(["-ui-slow", "4", "-ui-open", "galleryEmpire:board-vote"])
        hold(1.5)
        app.buttons["Play"].tap()
        hold(8)
    }

    func testF7CB02_BoardRejected() {
        launch(["-ui-slow", "4", "-ui-open", "galleryEmpire:board-rejected"])
        hold(1.5)
        app.buttons["Play"].tap()
        hold(8)
    }

    func testF7CB03_BoardRoomLive() {
        launch(["-showcase-board", "-ui-slow", "1", "-ui-open", "entity:0:boardroom"])
        let call = app.buttons["board-call-meeting"]
        var tries = 0
        while !call.isHittable && tries < 8 {
            app.swipeUp()
            tries += 1
        }
        call.tap()
        hold(6)
    }

    func testF7CB04_BoardReduced() {
        launch(["-ui-slow", "1", "-ui-reduce-motion", "YES", "-ui-open", "galleryEmpire:board-vote"])
        hold(1.5)
        app.buttons["Play"].tap()
        hold(4)
    }
}
