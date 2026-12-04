import XCTest

extension FilmTests {
    func testP01_TeamWall() {
        launch([])
        url("open?route=company:cafe:staff")
        hold(1.5)
        expect(app.scrollViews.firstMatch)
        app.scrollViews.firstMatch.swipeUp()
        hold(1)
    }

    func testP02_TeamLayOff() {
        launch([])
        url("open?route=company:cafe:staff")
        hold(1.5)
        expect(app.buttons["team-layoff"])
        app.buttons["team-layoff"].tap()
        hold(1)
        expect(app.buttons["team-layoff-hold"])
        app.buttons["team-layoff-hold"].press(forDuration: 1.4)
        hold(3)
    }

    func testP03_TeamReduced() {
        launch(["-ui-reduce-motion", "YES"])
        url("open?route=company:cafe:staff")
        hold(1.5)
        expect(app.buttons["team-layoff"])
        app.buttons["team-layoff"].tap()
        hold(1)
        expect(app.buttons["team-layoff-hold"])
        app.buttons["team-layoff-hold"].press(forDuration: 1.4)
        hold(3)
    }
}
