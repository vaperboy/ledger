import XCTest

extension FilmTests {
    func testF7CH01_FranchiseMap() {
        launch(["-showcase-empire", "-ui-open", "franchising:gym", "-ui-slow", "1"])
        hold(4)
    }

    func testF7CH02_BrandMeeting() {
        launch(["-ui-open", "group", "-ui-slow", "1"])
        hold(1)
        app.buttons["Add to group"].tap()
        app.buttons["Take a franchise"].tap()
        app.buttons["Meet the brand"].firstMatch.tap()
        hold(2)
        app.buttons["Royalty"].tap()
        hold(0.6)
        for _ in 0..<4 {
            app.buttons["Lower the royalty"].tap()
            hold(0.5)
        }
    }
}
