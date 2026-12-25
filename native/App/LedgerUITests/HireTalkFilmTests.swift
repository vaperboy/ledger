import XCTest

extension FilmTests {
    private func hireTalkClip(_ extra: [String]) {
        launch(extra)
        url("open?route=hire:cafe")
        hold(1.5)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hire-role-'")).firstMatch.tap()
        app.buttons["hire-method-agency"].tap()
        app.buttons["hire-engage-agency"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pay'")).firstMatch.tap()
        hold(1.5)
        app.buttons["hire-talk-terms"].firstMatch.tap()
        hold(3)
        expect(app.buttons["chat-answer-0"])
        app.buttons["chat-answer-0"].tap()
        if app.buttons["hire-talk-send"].waitForExistence(timeout: 3) {
            app.buttons["chat-answer-2"].tap()
            app.buttons["hire-talk-send"].tap()
        } else {
            expect(app.buttons["chat-answer-0"])
            app.buttons["chat-answer-0"].tapConfirming(app)
        }
        hold(3)
    }

    func testP13_ManagerHireTalkGoesBackToManager() {
        launch(["-ui-no-prompts"])
        url("open?route=company:cafe")
        hold(2)
        let team: XCUIElement = app.buttons["company-tab-team"].firstMatch
        expect(team)
        team.tap()
        let row: XCUIElement = app.buttons["manager-row"].firstMatch
        var tries: Int = 0
        while !row.isHittable && tries < 6 { app.swipeUp(velocity: .slow); tries += 1 }
        expect(row)
        row.tap()
        let search: XCUIElement = app.buttons["manager-search"].firstMatch
        expect(search)
        search.tap()
        let confirm: XCUIElement = app.buttons["confirm-go"]
        if confirm.waitForExistence(timeout: 2) { confirm.tap() }
        let hire: XCUIElement = app.buttons["hire-talk-terms"].firstMatch
        tries = 0
        while !hire.isHittable && tries < 6 { app.swipeUp(velocity: .slow); tries += 1 }
        expect(hire)
        hire.tap()
        expect(app.buttons["chat-answer-0"], 20)
        let edge: XCUICoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
        expect(app.buttons["manager-search"].firstMatch)
        XCTAssertFalse(app.buttons["manager-row"].isHittable, "swipe back left the whole Manager page")
    }

    func testP10_HireTalk() {
        hireTalkClip([])
    }

    func testP11_HireTalkReduced() {
        hireTalkClip(["-ui-reduce-motion", "YES"])
    }
}
