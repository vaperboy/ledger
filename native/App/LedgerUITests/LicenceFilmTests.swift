import XCTest

extension FilmTests {
    func testP60_LicenceStamp() {
        launch([])
        url("open?route=gallery:people")
        expect(app.buttons["gallery-people-licences"])
        app.buttons["gallery-people-licences"].tap()
        hold(1.5)
        let apply = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'licence-apply-'")).firstMatch
        expect(apply)
        apply.tap()
        hold(2.5)
        XCTAssertFalse(app.buttons["licence-sign"].exists, "a licence is applied for from its price chip, with no signing page")
    }
}
