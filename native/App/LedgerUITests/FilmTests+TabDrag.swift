import XCTest

extension FilmTests {
    private func centre(_ element: XCUIElement) -> XCUICoordinate {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    }

    func testTabDragFromHomeToStore() {
        launch([])
        let home = app.buttons["next-day"]
        let store = app.buttons["tab-Store"]
        expect(home)
        expect(store)
        centre(home).press(forDuration: 0.05, thenDragTo: centre(store), withVelocity: .slow, thenHoldForDuration: 0.3)
        expect(app.buttons["tab-Home"])
        hold(1)
        XCTAssertTrue(store.isSelected)
    }

    func testTabDragAndReturnStaysHome() {
        launch([])
        let home = app.buttons["next-day"]
        expect(home)
        let start = centre(home)
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 24, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.4)
        hold(1)
        XCTAssertTrue(home.exists)
        XCTAssertFalse(app.buttons["tab-Store"].isSelected)
    }
}
