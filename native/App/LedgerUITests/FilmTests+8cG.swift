import XCTest

extension FilmTests {
    func testF8cG1_WorldOverview() {
        launch(["-ui-open", "world:overview", "-ui-slow", "4"])
        hold(6)
    }

    func testF8cG2_RoomGrow() {
        launch(["-ui-open", "world:overview", "-ui-slow", "4"])
        hold(1.5)
        app.buttons["world-tile-record"].tap()
        hold(2)
        app.navigationBars.buttons.firstMatch.tap()
        hold(3)
    }

    func testF8cG3_RoomReduced() {
        launch(["-ui-open", "world:overview", "-ui-slow", "4", "-ui-reduce-motion", "YES"])
        hold(1.5)
        app.buttons["world-tile-record"].tap()
        hold(2)
        app.navigationBars.buttons.firstMatch.tap()
        hold(1.5)
    }
}
