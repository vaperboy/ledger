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
        if buy.waitForExistence(timeout: 4) { buy.tapConfirming(app) }
        hold(7)
    }

    func testF8bG_HeaderStaysPutOnEveryTab() {
        launch(["-ui-signed-in", "-ui-open", "app:marketplace"])
        let tabs = ["Browse", "Auctions", "Deals", "My listings"]
        let title = app.staticTexts["Marketplace"].firstMatch
        let first = app.buttons["phone-tab-Browse"]
        expect(first)
        var tabFrames: [CGRect] = []
        var titleFrames: [CGRect] = []
        for name in tabs {
            let tab = app.buttons["phone-tab-" + name]
            expect(tab)
            tab.tap()
            hold(1.5)
            tabFrames.append(first.frame)
            titleFrames.append(title.frame)
        }
        for (i, name) in tabs.enumerated() {
            XCTAssertEqual(tabFrames[i].minY, tabFrames[0].minY, accuracy: 0.5, "the submenu moved on " + name)
            XCTAssertEqual(titleFrames[i].minY, titleFrames[0].minY, accuracy: 0.5, "the header moved on " + name)
        }
    }

    func testF8bG_ProfileSectionsStayClearOfTheBottomBar() {
        launch(["-ui-signed-in", "-ui-open", "app:profile"])
        let bar = app.buttons["tab-Store"]
        expect(bar)
        for name in ["Records", "Profile"] {
            let tab = app.buttons["profile-tab-" + name]
            expect(tab)
            tab.tap()
            hold(1.5)
            XCTAssertLessThan(tab.frame.maxY, bar.frame.minY, "the profile sections cover the bottom bar")
            XCTAssertLessThan(tab.frame.maxY, app.windows.firstMatch.frame.midY, "the profile sections left the top of the screen")
        }
    }
}
