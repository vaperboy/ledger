import XCTest

extension FilmTests {
    private func firstStayListing() -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'stay-listing-'")).firstMatch
    }

    func testF8bB_StayOpen() {
        launch(["-ui-slow", "4", "-ui-open", "app:airStay"])
        hold(1.5)
        firstStayListing().tap()
        hold(6)
    }

    func testF8bB_StayRent() {
        launch(["-ui-slow", "2", "-ui-open", "app:airStay"])
        hold(1.5)
        firstStayListing().tap()
        _ = app.buttons["stay-rent"].waitForExistence(timeout: 20)
        hold(1.5)
        app.buttons["stay-rent"].press(forDuration: 1.3)
        hold(8)
    }

    func testF8bB_StayOpenReduced() {
        launch(["-ui-open", "app:airStay", "-ui-reduce-motion", "YES"])
        hold(1.5)
        firstStayListing().tap()
        hold(3)
    }
}
