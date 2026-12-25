import XCTest

final class FilmTests7CC: XCTestCase {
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

    private func openEntry(_ title: String) {
        let section = app.buttons["gallery-section-empireSale"]
        if section.waitForExistence(timeout: 20) { section.tap() }
        let entry = app.buttons[title].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        entry.tap()
    }

    private func play() {
        let button = app.buttons["Play"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
    }

    func testF7CC01_Ladder() {
        launch(["-showcase", "-ui-slow", "4", "-ui-open", "gallery"])
        openEntry("Bid ladder climbing")
        play()
        Thread.sleep(forTimeInterval: 6)
    }

    func testF7CC02_SoldMoment() {
        launch(["-ui-slow", "4", "-ui-open", "gallery"])
        openEntry("Sold moment")
        play()
        Thread.sleep(forTimeInterval: 10)
    }

    func testF7CC03_SellSheet() {
        launch(["-showcase", "-showcase-empire", "-ui-slow", "1", "-ui-open", "entity:trade:bakery:money"])
        let part = app.descendants(matching: .any)["owners-sell-part"].firstMatch
        XCTAssertTrue(part.waitForExistence(timeout: 30))
        part.tap()
        let open = app.descendants(matching: .any)["sell-open-public"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()
        let slider = app.otherElements["sell-percent"]
        XCTAssertTrue(slider.waitForExistence(timeout: 10))
        let from = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5))
        let to = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: to)
        Thread.sleep(forTimeInterval: 2)
    }
}
