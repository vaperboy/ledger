import XCTest

extension FilmTests {
    func testF8cK1_Friends() {
        launch(["-ui-signed-in", "-ui-open", "app:profile", "-ui-slow", "4"])
        hold(1)
        app.buttons["profile-add-friend"].tap()
        hold(5)
    }

    func testF8cK2_GiftTravel() {
        launch(["-ui-open", "gallery-8c-gift", "-ui-slow", "4"])
        hold(7)
    }

    func testF8cK3_Reduced() {
        launch(["-ui-open", "gallery-8c-gift", "-ui-slow", "4", "-ui-reduce-motion", "YES"])
        hold(5)
    }
}
