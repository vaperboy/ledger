import XCTest

final class TabSwipeTests: TourCase {
    override var extraLaunchArguments: [String] { ["-showcase-rich", "-ui-coach-off", "-ui-no-prompts"] }

    private func page(_ i: Int) -> XCUIElement {
        app.descendants(matching: .any)["segment-page-\(i)"].firstMatch
    }

    private var companyCard: XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch
    }

    private func openCompany() {
        XCTAssertTrue(waitForHome())
        XCTAssertTrue(companyCard.waitForExistence(timeout: 10))
        companyCard.tap()
        XCTAssertTrue(page(0).waitForExistence(timeout: 10))
    }

    func testASwipeMovesToTheNextTabAndBack() {
        openCompany()
        page(0).swipeLeft()
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["company-tab-manage"].isSelected)
        page(1).swipeRight()
        XCTAssertTrue(page(0).waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["company-tab-dashboard"].isSelected)
    }

    func testTheLeftEdgeStillGoesBack() {
        openCompany()
        page(0).swipeLeft()
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.6))
        let far = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.6))
        edge.press(forDuration: 0.05, thenDragTo: far)
        XCTAssertTrue(companyCard.waitForExistence(timeout: 5))
    }

    func testASidewaysRowKeepsItsOwnSwipe() {
        openCompany()
        XCTAssertTrue(app.buttons["company-customise"].waitForExistence(timeout: 5))
        app.buttons["company-customise"].tap()
        let logo = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'company-logo-'")).firstMatch
        XCTAssertTrue(logo.waitForExistence(timeout: 10))
        let tab = app.buttons["company-look-logo"]
        XCTAssertTrue(tab.isSelected)
        logo.swipeLeft()
        XCTAssertTrue(tab.isSelected)
        XCTAssertFalse(app.buttons["company-look-banner"].isSelected)
    }

    func testThePassRoadKeepsItsOwnSwipe() {
        XCTAssertTrue(waitForHome())
        app.open(URL(string: "ledger://test/open?route=seasonPass")!)
        let open = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        if open.waitForExistence(timeout: 2) { open.tap() }
        let road = app.scrollViews["season-track"].firstMatch
        XCTAssertTrue(road.waitForExistence(timeout: 10))
        let tab = app.buttons["goals-tab-Pass"]
        XCTAssertTrue(tab.isSelected)
        road.swipeRight()
        road.swipeLeft()
        XCTAssertTrue(tab.isSelected)
        XCTAssertFalse(app.buttons["goals-tab-Missions"].isSelected)
    }
}
