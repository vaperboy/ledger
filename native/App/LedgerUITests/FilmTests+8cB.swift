import XCTest

extension FilmTests {
    func testF8cB1_MarketOpen() {
        launch(["-ui-open", "app:market", "-ui-slow", "4"])
        hold(5)
    }

    func testF8cB2_Tabs() {
        launch(["-ui-open", "app:market", "-ui-slow", "4"])
        hold(1)
        app.buttons["market-tab-Exchange"].tap()
        app.buttons["market-tab-Prices"].tap()
        hold(1)
        app.buttons["market-tab-Invest"].tap()
        app.buttons["market-tab-Overview"].tap()
        hold(2)
    }

    func testF8cB3_Reduced() {
        launch(["-ui-open", "app:market", "-ui-slow", "4", "-ui-reduce-motion", "YES"])
        hold(4)
    }
}
