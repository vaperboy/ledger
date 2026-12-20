import XCTest

extension FilmTests {
    func testF8cJ1_Countries() {
        launch(["-ui-open", "world:overview", "-ui-slow", "1"])
        hold(1.5)
        app.buttons["world-tab-Countries"].tap()
        hold(1.5)
        app.buttons["world-country-FR"].tap()
        hold(2)
    }

    func testF8cJ2_People() {
        launch(["-ui-open", "world:overview", "-ui-slow", "1"])
        hold(1.5)
        app.buttons["world-tab-People"].tap()
        hold(2.5)
    }
}
