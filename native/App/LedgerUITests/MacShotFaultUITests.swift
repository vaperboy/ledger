import XCTest

final class MacShotFaultUITests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(_ arguments: [String]) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }

    private func press(_ id: String, wait: TimeInterval = 20) {
        let button: XCUIElement = app.buttons[id].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: wait), "no \(id)")
        button.tap()
    }

    func testTheTermsTextEndsAboveTheFooter() {
        launch(["-showcase", "-ui-first-launch", "-ledger.terms.accepted", "NO", "-ui-calm", "-ui-no-tracking", "-ui-coach-off"])
        press("start-have-account")
        let accept: XCUIElement = app.buttons["terms-accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 8))
        let age: XCUIElement = app.staticTexts["By continuing you confirm you are 18 or older."]
        let text: XCUIElement = app.scrollViews.firstMatch
        XCTAssertLessThanOrEqual(text.frame.maxY, age.frame.minY + 0.5, "the terms text runs behind the age line")
        XCTAssertLessThanOrEqual(text.frame.maxY, accept.frame.minY + 0.5, "the terms text runs behind the button")
    }

    func testTheCoachLineCoversNothingOnTheFirstTradePage() {
        launch(["-showcase", "-showcase-no-game", "-ui-no-prompts", "-ui-calm"])
        press("start-new", wait: 60)
        let accept: XCUIElement = app.buttons["terms-accept"]
        if accept.waitForExistence(timeout: 3) { accept.tap() }
        for id in ["avatar-continue", "founder-next-name", "country-UK", "founder-start"] { press(id) }
        press("home-start-business", wait: 90)
        let bubble: XCUIElement = app.descendants(matching: .any)["coach-bubble"].firstMatch
        XCTAssertTrue(bubble.waitForExistence(timeout: 20), "no coach line")
        let line: CGRect = bubble.frame
        let others: [XCUIElement] = [app.buttons["first-trade-open"], app.buttons["start-see-all"]] + app.staticTexts.allElementsBoundByIndex
        for other in others where other.exists && !line.contains(other.frame) {
            XCTAssertFalse(line.intersects(other.frame), "the coach line covers \(other.label)")
        }
    }
}
