import XCTest

extension FilmTests {
    func testF8bE_Showroom() {
        launch(["-ui-slow", "1", "-ui-open", "app:luxury"])
        hold(1.5)
        app.swipeUp()
        hold(2)
        app.swipeUp()
        hold(2)
    }

    func testF8bE_Buy() {
        launch(["-ui-slow", "2", "-ui-open", "app:luxury"])
        hold(1.5)
        app.buttons["luxury-hero"].tap()
        hold(1.5)
        app.buttons["luxury-confirm"].press(forDuration: 1.3)
        hold(9)
    }
}
