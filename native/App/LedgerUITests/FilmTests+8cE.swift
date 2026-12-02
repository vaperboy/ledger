import XCTest

extension FilmTests {
    func testF8cE1_Overview() {
        launch(["-ui-open", "app:market", "-ui-slow", "4"])
        hold(5)
    }

    func testF8cE2_CompanyMarket() {
        launch(["-ui-open", "app:market", "-ui-slow", "4"])
        hold(1.5)
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "market-company-")).firstMatch.tap()
        hold(4)
    }

    func testF8cE3_Analyst() {
        launch(["-ui-open", "app:market", "-ui-slow", "4"])
        hold(1.5)
        app.buttons["market-data-analyst"].tap()
        hold(3)
    }
}
