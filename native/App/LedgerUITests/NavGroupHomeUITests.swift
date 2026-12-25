import XCTest

final class NavGroupHomeUITests: TourCase {
    override var extraLaunchArguments: [String] { ["-showcase-empire", "-ui-open", "group", "-ui-calm", "-ui-coach-off", "-ui-no-prompts"] }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func first(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    private func press(_ target: XCUIElement, _ name: String) {
        XCTAssertTrue(target.waitForExistence(timeout: 30), "\(name) is not shown")
        for _ in 0..<8 where !target.isHittable { app.swipeUp(velocity: .slow) }
        target.tap()
    }

    private func back() {
        press(app.buttons["back-button"].firstMatch, "Back")
    }

    private func swipeFromTheEdge() {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    func testBackFromACompanyReturnsToTheCompaniesList() {
        press(app.buttons["group-more"], "More")
        press(app.buttons["group-companies"], "Companies")
        press(first("group-entity-"), "a company")
        XCTAssertTrue(element("group-tab-Overview").waitForExistence(timeout: 10))
        back()
        XCTAssertTrue(first("group-companies-sort-").waitForExistence(timeout: 8), "Back did not return to Companies")
    }

    func testBackFromACompanyReturnsToWhoOwnsWhat() {
        press(app.buttons["group-more"], "More")
        press(app.buttons["group-structure"], "Who owns what")
        press(first("group-entity-"), "a company")
        XCTAssertTrue(element("group-tab-Overview").waitForExistence(timeout: 10))
        back()
        XCTAssertTrue(app.staticTexts["Who owns what"].waitForExistence(timeout: 8), "Back did not return to Who owns what")
    }

    func testChoosingTheGroupTabAgainReturnsToTheGroupHome() {
        press(app.buttons["group-home-tab-People"], "People")
        press(app.buttons["tab-Group"], "the Group tab")
        XCTAssertTrue(app.buttons["group-add"].waitForExistence(timeout: 8))
    }

    func testTheEdgeSwipeInFoundingGoesBackOneStep() {
        press(app.buttons["group-add"], "Add to group")
        press(element("group-add-company"), "Start a new company")
        press(first("trade-"), "a trade")
        press(app.buttons["new-company-start"], "Open my own")
        XCTAssertTrue(app.buttons["new-company-review"].waitForExistence(timeout: 10))
        swipeFromTheEdge()
        XCTAssertTrue(app.buttons["new-company-start"].waitForExistence(timeout: 8), "the swipe did not go back one step")
    }

    func testTheHeaderArrowInFoundingGoesBackOneStep() {
        press(app.buttons["group-add"], "Add to group")
        press(element("group-add-company"), "Start a new company")
        press(first("trade-"), "a trade")
        press(app.buttons["new-company-start"], "Open my own")
        XCTAssertTrue(app.buttons["new-company-review"].waitForExistence(timeout: 10))
        back()
        XCTAssertTrue(app.buttons["new-company-start"].waitForExistence(timeout: 8), "the arrow did not go back one step")
    }

    func testTheSignatureBoxShowsWithoutScrolling() {
        press(app.buttons["group-add"], "Add to group")
        press(element("group-add-company"), "Start a new company")
        press(first("trade-"), "a trade")
        press(app.buttons["new-company-start"], "Open my own")
        for _ in 0..<3 {
            app.leaveFoundingMap()
            if app.buttons["new-company-pay"].exists { break }
            press(app.buttons["new-company-review"], "Next")
        }
        XCTAssertTrue(app.buttons["new-company-pay"].waitForExistence(timeout: 10))
        let pad: XCUIElement = element("signature-pad")
        XCTAssertTrue(pad.waitForExistence(timeout: 8))
        XCTAssertLessThanOrEqual(pad.frame.maxY, app.buttons["new-company-pay"].frame.minY, "the signature box is under the bottom bar")
    }
}

final class NavGroupHomeFirstLaunchUITests: XCTestCase {
    private var app: XCUIApplication!

    private func press(_ id: String, wait: TimeInterval = 30) {
        let target: XCUIElement = app.buttons[id].firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: wait), "\(id) is not shown")
        for _ in 0..<8 where !target.isHittable { app.swipeUp(velocity: .slow) }
        target.tap()
    }

    private func launch(_ arguments: [String]) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }

    func testTheTermsPageCanBeClosed() {
        launch(["-showcase", "-ui-first-launch", "-ledger.terms.accepted", "NO", "-ui-calm", "-ui-no-tracking", "-ui-coach-off"])
        press("start-have-account")
        press("terms-close")
        XCTAssertTrue(app.buttons["start-new"].waitForExistence(timeout: 8), "closing the terms did not return to the start")
    }

    func testBackFromEveryTradeReturnsToTheFourChoices() {
        launch(["-showcase", "-showcase-no-game", "-ui-no-prompts", "-ui-calm", "-ui-coach-off"])
        press("start-new", wait: 60)
        let accept: XCUIElement = app.buttons["terms-accept"]
        if accept.waitForExistence(timeout: 3) { accept.tap() }
        for id in ["avatar-continue", "founder-next-name", "country-UK", "founder-start"] { press(id) }
        press("home-start-business", wait: 90)
        press("start-see-all")
        press("back-button")
        XCTAssertTrue(app.buttons["start-see-all"].waitForExistence(timeout: 8), "Back left founding instead of the four choices")
    }
}
