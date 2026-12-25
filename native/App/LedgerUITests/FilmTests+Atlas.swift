import XCTest

extension FilmTests {
    func testF8bD_ShieldLock() {
        launch(["-ui-slow", "2", "-ui-open", "app:atlas"])
        hold(1.5)
        let policy = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'atlas-policy-'")).firstMatch
        expect(policy)
        policy.tap()
        hold(1)
        expect(app.buttons["atlas-confirm"])
        app.buttons["atlas-confirm"].tapConfirming(app)
        hold(9)
    }

    func testF8bD_ShieldLockReduced() {
        launch(["-ui-slow", "2", "-ui-reduce-motion", "YES", "-ui-open", "app:atlas"])
        hold(1.5)
        let policy = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'atlas-policy-'")).firstMatch
        expect(policy)
        policy.tap()
        hold(1)
        expect(app.buttons["atlas-confirm"])
        app.buttons["atlas-confirm"].tapConfirming(app)
        hold(6)
    }

    func testAtlasMatchesTheMockupWithOneHeaderLineAndNoTabs() {
        launch(["-ui-open", "app:atlas"])
        hold(1.5)
        expect(app.buttons["atlas-claims-open"])
        XCTAssertFalse(app.buttons["atlas-tab-Cover"].exists)
        XCTAssertFalse(app.buttons["phone-home-button"].exists)
        let back = app.buttons["back-button"]
        XCTAssertEqual(back.frame.midY, app.buttons["atlas-claims-open"].frame.midY, accuracy: 4)
        app.buttons["atlas-claims-open"].tap()
        hold(1)
        XCTAssertTrue(app.descendants(matching: .any)["atlas-claims"].waitForExistence(timeout: 5))
    }
}
