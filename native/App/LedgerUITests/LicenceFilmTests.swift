import XCTest

extension FilmTests {
    func testP60_LicenceStamp() {
        launch([])
        url("open?route=gallery:people")
        app.buttons["gallery-people-licences"].tap()
        hold(1.5)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'licence-apply-'")).firstMatch.tap()
        hold(1)
        app.buttons["licence-sign"].press(forDuration: 1.1)
    }
}
