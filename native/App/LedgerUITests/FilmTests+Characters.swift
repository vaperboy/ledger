import XCTest

extension FilmTests {
    private func picture(_ name: String) {
        hold(2.5)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func wear(_ id: String) {
        let item = app.buttons["wardrobe-item-" + id]
        XCTAssertTrue(item.waitForExistence(timeout: 10), id)
        item.tap()
        let use = app.buttons["wardrobe-use"]
        if use.waitForExistence(timeout: 5) { use.tap() }
    }

    func testF130_Characters() {
        launch([])
        picture("shot-1-home")
        url("open?route=customise")
        picture("shot-3-mylook-clothes")
        app.buttons["wardrobe-tab-Hair"].tap()
        picture("shot-4-mylook-hair")
        app.buttons["wardrobe-tab-Face"].tap()
        picture("shot-5-mylook-face")
        app.buttons["wardrobe-tab-Extras"].tap()
        picture("shot-6-mylook-extras")
        wear("glasses.square")
        wear("hat.beanie")
        wear("scarf.mustard")
        picture("shot-7-mylook-extras-worn")
    }

    func testF131_CharactersProfile() {
        launch(["-ui-open", "app:profile"])
        picture("shot-2-profile")
    }

    func testF132_CharactersRankings() {
        launch(["-ui-signed-in", "-ui-open", "app:rankings"])
        picture("shot-8-rankings")
        let row = app.scrollViews.buttons.element(boundBy: 0)
        if row.waitForExistence(timeout: 10) { row.tap() }
        picture("shot-9-friend")
    }
}
