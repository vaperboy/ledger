import XCTest

extension FilmTests {
    func testF8bA_Receipt() {
        launch(["-ui-slow", "4", "-ui-open", "gallery:brands"])
        hold(1.5)
        app.buttons["gallery-brand-receipt"].tap()
        hold(7)
    }

    func testF8bA_ReceiptReduced() {
        launch(["-ui-slow", "4", "-ui-open", "gallery:brands", "-ui-reduce-motion", "YES"])
        hold(1.5)
        app.buttons["gallery-brand-receipt"].tap()
        hold(5)
    }
}
