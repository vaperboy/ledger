import XCTest

extension FilmTests {
    private func openMenu(_ extra: [String]) {
        launchWithoutHome(["-ui-menu"] + extra)
        expect(app.buttons["start-continue"], 420)
        hold(2)
    }

    private func continueToHome() {
        app.buttons["start-continue"].tap()
        expect(app.buttons["next-day"], 30)
        XCTAssertFalse(app.buttons["start-continue"].exists, "the menu stayed after Continue")
    }

    func testF130_StartMenu() {
        openMenu(["-ui-away"])
        expect(app.descendants(matching: .any)["start-away"], 12)
        let next = app.buttons["next-day"]
        XCTAssertFalse(next.exists && next.isHittable, "Home can be reached behind the menu")
        still("start-menu-with-news")
        continueToHome()
        hold(2)
        still("start-menu-home-after-continue")
        app.terminate()
        openMenu([])
        XCTAssertFalse(app.descendants(matching: .any)["start-away"].exists, "news shown when nothing happened")
        still("start-menu-without-news")
        app.terminate()
        openMenu(["-ui-away", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.buttons["start-continue"].isHittable, "Continue is out of reach at the largest text size")
        still("start-menu-largest-text")
        app.swipeUp()
        hold(1)
        XCTAssertTrue(app.buttons["start-continue"].isHittable, "Continue is out of reach after scrolling")
        still("start-menu-largest-text-scrolled")
        continueToHome()
    }

    func testF131_StartMenuNotAfterBackground() {
        openMenu([])
        continueToHome()
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 5)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60), "the app did not come back")
        hold(3)
        XCTAssertFalse(app.buttons["start-continue"].exists, "the menu came back after the background")
        XCTAssertFalse(app.descendants(matching: .any)["start-menu"].exists, "the menu came back after the background")
        XCTAssertTrue(app.buttons["next-day"].waitForExistence(timeout: 10), "Home not shown after the background")
        still("start-menu-back-from-background")
    }
}
