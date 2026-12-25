import XCTest

final class FilmTests7CE: XCTestCase {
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
            if app.buttons["next-day"].exists || app.staticTexts["Net worth"].exists || app.otherElements["popup-card"].exists { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("Home not shown")
    }

    func hold(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
        XCTAssertEqual(app.state, .runningForeground, "the app left the foreground or crashed")
    }

    func first(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    func testF7CE01_OpenEntity() {
        launch(["-showcase-empire", "-ui-slow", "4", "-ui-open", "group"])
        hold(1.5)
        let row = first("group-entity-")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        hold(3)
    }

    func testF7CE02_LocationsEntity() {
        launch(["-showcase-empire", "-ui-open", "entity:locations:overview"])
        hold(3)
    }

    func testF7CE03_TreeExpand() {
        launch(["-showcase-empire", "-ui-slow", "4", "-ui-open", "group"])
        hold(1.5)
        let more = app.buttons["group-more"]
        for _ in 0..<6 where !more.isHittable { app.swipeUp() }
        more.tap()
        let structure = app.buttons["group-structure"]
        for _ in 0..<6 where !structure.isHittable { app.swipeUp() }
        structure.tap()
        let node = first("group-entity-")
        XCTAssertTrue(node.waitForExistence(timeout: 10))
        node.tap()
        hold(2.5)
    }

    func testF7CE04_GroupRoot() {
        launch(["-showcase-empire", "-ui-open", "group"])
        hold(1)
    }
}
