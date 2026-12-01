import XCTest

extension FilmTests {
    func testF8bG_Ladder() {
        launch(["-ui-slow", "1", "-ui-signed-in", "-ui-open", "app:auctions"])
        hold(2)
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'auction-'")).firstMatch
        if card.waitForExistence(timeout: 6) { card.tap() }
        hold(8)
    }

    func testF8bG_BuyNow() {
        launch(["-ui-slow", "1", "-ui-signed-in", "-ui-open", "app:auctions"])
        hold(2)
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'auction-'")).firstMatch
        if card.waitForExistence(timeout: 6) { card.tap() }
        let buy = app.buttons["auction-buy-now"]
        if buy.waitForExistence(timeout: 4) { buy.press(forDuration: 1.3) }
        hold(7)
    }
}
