import XCTest

extension FilmTests {
    func testF90_SuppliesRunOut() {
        launch(["-showcase-supplies", "-ui-coach-off", "-ui-no-prompts", "-ui-slow", "2"])
        hold(1.5)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch.tap()
        hold(2)
        app.buttons["company-tab-manage"].tap()
        hold(1.5)
        reach(app.buttons["manage-suppliers"]).tap()
        expect(app.buttons["supplies-order"])
        hold(3)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'suppliers-choose-'")).firstMatch.tap()
        expect(app.buttons["supplier-sign"])
        hold(3)
        app.swipeUp()
        hold(3)
    }

    private func reach(_ element: XCUIElement) -> XCUIElement {
        var drags = 0
        while !element.isHittable && drags < 6 {
            app.swipeUp()
            drags += 1
        }
        return element
    }
}
