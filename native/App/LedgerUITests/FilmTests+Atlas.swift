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
        app.buttons["atlas-confirm"].press(forDuration: 1.3)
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
        app.buttons["atlas-confirm"].press(forDuration: 1.3)
        hold(6)
    }
}
