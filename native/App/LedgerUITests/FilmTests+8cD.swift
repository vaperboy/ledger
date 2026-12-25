import XCTest

extension FilmTests {
    private func placeIndexOrder() {
        app.buttons["market-tab-Exchange"].tap()
        hold(1)
        app.buttons["exchange-share-srv:wi"].tap()
        hold(1)
        app.buttons["ticket-limit-Band high"].tap()
        app.buttons["ticket-place"].tap()
        hold(1)
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    private func closeAndReturn() {
        url("open?route=home")
        hold(1)
        url("event?name=day")
        hold(3)
        url("open?route=app:market")
        hold(1)
        app.buttons["market-tab-Exchange"].tap()
    }

    func testF8cD1_ClosingBell() {
        launch(["-ui-slow", "4", "-ui-open", "app:market"])
        hold(1.5)
        placeIndexOrder()
        closeAndReturn()
        hold(12)
    }

    func testF8cD2_ClosingBellReduced() {
        launch(["-ui-slow", "4", "-ui-reduce-motion", "YES", "-ui-open", "app:market"])
        hold(1.5)
        placeIndexOrder()
        closeAndReturn()
        hold(8)
    }

    func testF8cD3_Prices() {
        launch(["-ui-slow", "4", "-ui-open", "app:market"])
        hold(1.5)
        app.buttons["market-tab-Exchange"].tap()
        app.buttons["market-tab-Prices"].tap()
        hold(4)
    }

    func testF8cD4_Players() {
        launch(["-ui-slow", "4", "-ui-open", "app:market"])
        hold(1.5)
        app.buttons["market-tab-Exchange"].tap()
        app.buttons["market-tab-Players"].tap()
        hold(4)
    }
}
