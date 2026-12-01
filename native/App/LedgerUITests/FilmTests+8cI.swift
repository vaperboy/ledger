import XCTest

extension FilmTests {
    func testF8cI1_Donate() {
        launch(["-ui-open", "world:donate", "-ui-slow", "4"])
        hold(1.5)
        app.buttons["1% of cash"].tap()
        hold(0.5)
        app.buttons["donate-give"].press(forDuration: 1.4)
        hold(5)
    }

    func testF8cI2_Record() {
        launch(["-ui-open", "world:record", "-ui-slow", "4"])
        hold(1.5)
        app.buttons["Watchlist"].tap()
        hold(2)
    }

    func testF8cI3_Shadow() {
        launch(["-ui-open", "world:shadow", "-ui-slow", "4"])
        hold(1.5)
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Adds about")).firstMatch.tap()
        hold(1)
        app.buttons["I have read this. Continue"].tap()
        hold(3)
    }

    func testF8cI4_DonateReduced() {
        launch(["-ui-open", "world:donate", "-ui-slow", "4", "-ui-reduce-motion", "YES"])
        hold(1.5)
        app.buttons["1% of cash"].tap()
        hold(0.5)
        app.buttons["donate-give"].press(forDuration: 1.4)
        hold(3)
    }
}
