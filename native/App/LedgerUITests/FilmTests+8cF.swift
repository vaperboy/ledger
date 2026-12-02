import XCTest

extension FilmTests {
    private func openInvest() {
        url("open?route=market:invest")
        hold(1.5)
    }

    func testF8cF1_Invest() {
        launch(["-showcase-rich", "-ui-slow", "4"])
        hold(1.5)
        openInvest()
        hold(3.5)
    }

    func testF8cF2_Position() {
        launch(["-showcase-rich", "-ui-slow", "4"])
        hold(1.5)
        openInvest()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'invest-position-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        hold(4)
    }

    func testF8cF3_FundCommit() {
        launch(["-showcase-rich", "-ui-slow", "4"])
        hold(1.5)
        openInvest()
        let commit = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'invest-fund-offer-'")).firstMatch
        XCTAssertTrue(commit.waitForExistence(timeout: 10))
        commit.tap()
        hold(2)
        let go = app.buttons["confirm-go"]
        if go.waitForExistence(timeout: 5) { go.press(forDuration: 3) }
        hold(6)
    }
}
