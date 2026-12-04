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
        expect(app.buttons["chat-answer-0"])
        app.buttons["chat-answer-0"].press(forDuration: 1.4)
        hold(3)
    }

    func testP10_HireTalk() {
        hireTalkClip([])
    }

    func testP11_HireTalkReduced() {
        hireTalkClip(["-ui-reduce-motion", "YES"])
    }
}
