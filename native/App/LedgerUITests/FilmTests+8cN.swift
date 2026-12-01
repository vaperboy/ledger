import XCTest

extension FilmTests {
    func testF8cN1_Gallery() {
        launch(["-ui-open", "gallery:stage8c", "-ui-slow", "4"])
        hold(2.5)
        for id in ["ticker", "decree", "ballot", "gift", "listed", "bell"] {
            app.buttons["gallery-8c-" + id].tap()
            hold(2.5)
            if id != "listed" { app.swipeDown(velocity: .fast) }
        }
    }
}
