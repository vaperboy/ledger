import XCTest

extension FilmTests {
    func testF7CF01_JointVenture() {
        launch(["-showcase", "-showcase-empire", "-ui-calm", "-ui-slow", "1", "-ui-open", "company:bakery"])
        for _ in 0..<6 where !app.staticTexts["Partners"].exists { app.swipeUp() }
        hold(3)
    }

    func testF7CF02_GroupEditor() {
        launch(["-ui-slow", "1", "-ui-open", "app:profile"])
        app.staticTexts["Player groups"].firstMatch.tap()
        app.buttons["groups-create"].tap()
        let field = app.textFields["group-edit-name"]
        field.tap()
        field.typeText("Harbour Traders")
        hold(4)
    }
}
