import XCTest

final class FilmTests7CK: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    func launch(_ extra: [String]) {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments + ["-ui-calm"] + extra
        app.launch()
        let deadline = Date().addingTimeInterval(420)
        while Date() < deadline {
            if app.buttons["confirm-go"].exists || app.buttons["gallery-escrow-play"].exists || app.buttons["next-day"].exists || app.otherElements["popup-card"].exists { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("Screen not shown")
    }

    func testF7CK01_Ticket() {
        launch(["-ui-slow", "4", "-ui-open", "galleryEmpire:startup-ticket"])
        app.buttons["confirm-go"].press(forDuration: 1.6)
        Thread.sleep(forTimeInterval: 5)
    }

    func testF7CK02_TicketRefused() {
        launch(["-ui-slow", "4", "-ui-open", "galleryEmpire:startup-ticket"])
        app.buttons["gallery-ticket-refuse"].tap()
        app.buttons["confirm-go"].press(forDuration: 1.6)
        Thread.sleep(forTimeInterval: 4)
    }

    func testF7CK03_Escrow() {
        launch(["-ui-slow", "4", "-ui-open", "galleryEmpire:startup-escrow"])
        app.buttons["gallery-escrow-play"].tap()
        Thread.sleep(forTimeInterval: 4)
    }

    func testF7CK04_Browse() {
        launch(["-showcase-level", "25", "-ui-slow", "1", "-ui-open", "startups:browse"])
        Thread.sleep(forTimeInterval: 3)
    }
}
