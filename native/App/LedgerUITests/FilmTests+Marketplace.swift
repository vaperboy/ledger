import XCTest

extension FilmTests {
    private func firstMarketListing() -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'mk-listing-'")).firstMatch
    }

    private func openHaggle() {
        launch(["-ui-slow", "2", "-ui-open", "app:marketplace"])
        hold(1.5)
        firstMarketListing().tap()
        _ = app.buttons["mk-message"].waitForExistence(timeout: 20)
        app.buttons["mk-message"].tap()
        hold(1)
    }

    func testF8bF_Haggle() {
        openHaggle()
        for _ in 0..<3 {
            app.buttons["mk-discuss"].tap()
            hold(1.5)
        }
        hold(1)
    }

    func testF8bF_HaggleBuy() {
        openHaggle()
        app.buttons["mk-discuss"].tap()
        hold(1.5)
        app.buttons["mk-offer-buy"].press(forDuration: 1.3)
        hold(5)
    }
}
