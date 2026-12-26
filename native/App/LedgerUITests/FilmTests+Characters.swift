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
        for _ in 0..<6 where !(item.exists && item.isHittable) {
            let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "wardrobe-item-")).element(boundBy: 1)
            if row.exists { row.swipeLeft() }
        }
        XCTAssertTrue(item.waitForExistence(timeout: 10), id)
        item.tap()
        let use = app.buttons["wardrobe-use"]
        if use.waitForExistence(timeout: 5) { use.tap() }
    }

    func testF130_Characters() {
        launch([])
        picture("shot-1-home")
        launch(["-ui-open", "app:profile"])
        picture("shot-2-profile")
        launch([])
        url("open?route=customise")
        picture("shot-3-mylook-clothes")
        app.buttons["wardrobe-tab-Hair"].tap()
        picture("shot-4-mylook-hair")
        app.buttons["wardrobe-tab-Face"].tap()
        picture("shot-5-mylook-face")
        app.buttons["wardrobe-tab-Extras"].tap()
        picture("shot-6-mylook-extras")
        wear("glasses.round")
        wear("hat.cap")
        picture("shot-7-mylook-extras-worn")
        launch(["-ui-open", "app:rankings"])
        picture("shot-8-rankings")
        openRivalProfile()
        picture("shot-9-friend")
    }
}
