import XCTest

extension FilmTests {
    func testFPA1_ProductPictures() {
        launch(["-ui-slow", "2", "-ui-open", "company:cafe:salesMarket"])
        hold(2)
        let add = app.buttons["sales-add-item"]
        for _ in 0..<4 where !add.isHittable { app.swipeUp(); hold(0.5) }
        hold(2)
        if add.waitForExistence(timeout: 6) { add.tap() }
        hold(3)
    }
}
