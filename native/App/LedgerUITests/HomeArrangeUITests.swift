import XCTest

final class HomeArrangeUITests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    private func start() {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments + ["-showcase-unlock-all", "-ui-calm", "-ui-coach-off", "-ui-no-prompts"]
        app.launch()
        XCTAssertTrue(app.buttons["next-day"].waitForExistence(timeout: 60))
    }

    private func reach(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "not on screen: \(element)")
        for _ in 0..<5 where !element.isHittable { app.swipeUp() }
    }

    private func openArrange() {
        let arrange = app.buttons["home-arrange"]
        reach(arrange)
        arrange.tap()
        XCTAssertTrue(app.buttons["home-arrange-done"].waitForExistence(timeout: 10))
        app.swipeDown()
    }

    private func reset() {
        openArrange()
        let button = app.buttons["home-arrange-reset"]
        if button.isEnabled { button.tap() }
        app.buttons["home-arrange-done"].tap()
    }

    private var businessesAreFirst: Bool {
        let tile = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch
        let shortcuts = app.buttons["home-bank"]
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        XCTAssertTrue(shortcuts.waitForExistence(timeout: 10))
        return tile.frame.minY < shortcuts.frame.minY
    }

    func testBusinessesMovedFirstStayFirst() {
        start()
        reset()
        XCTAssertFalse(businessesAreFirst)
        openArrange()
        let handle = app.descendants(matching: .any)["home-arrange-handle-businesses"].firstMatch
        let top = app.descendants(matching: .any)["home-arrange-handle-shortcuts"].firstMatch
        reach(handle)
        XCTAssertTrue(top.waitForExistence(timeout: 10))
        let from = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let to = top.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        from.press(forDuration: 0.2, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        app.buttons["home-arrange-done"].tap()
        XCTAssertTrue(businessesAreFirst, "Businesses did not move first")
        app.buttons["tab-Group"].tap()
        app.buttons["tab-Home"].tap()
        XCTAssertTrue(businessesAreFirst, "the order was lost on leaving Home")
        app.terminate()
        start()
        XCTAssertTrue(businessesAreFirst, "the order was lost on relaunch")
        reset()
    }
}
