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

    func testF8cJ3_GovNews() {
        launch(["-ui-open", "app:news", "-ui-slow", "1"])
        hold(1.5)
        app.buttons["news-section-government"].tap()
        hold(3)
    }
}
