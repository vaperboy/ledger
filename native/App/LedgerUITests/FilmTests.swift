import XCTest

// Records one short clip per animation. The test ends exactly `window` seconds after the trigger,
// so the filmstrip script finds each clip by taking the last window + 1 seconds of its video.
final class FilmTests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    // Launches the calm showcase game and waits for Home, which is slow in a debug build.
    func launch(_ extra: [String]) {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments + ["-ui-calm"] + extra
        app.launch()
        let deadline = Date().addingTimeInterval(420)
        while Date() < deadline {
            if app.buttons["next-day"].exists || app.staticTexts["Net worth"].exists { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("Home not shown")
    }

    func url(_ s: String) {
        app.open(URL(string: "ledger://test/" + s)!)
        let open = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        if open.waitForExistence(timeout: 2) { open.tap() }
    }

    func hold(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    // Builds the showcase cache; not filmed.
    func testF00_Warm() {
        launch([])
    }

    func testF01_DayTurn() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=day")
        hold(8)
    }

    func testF02_WeekClose() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=week")
        hold(10)
    }

    func testF03_Trophy() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("event?name=celebration.trophy")
        hold(10)
    }

    func testF04_TabSwitch() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        app.buttons["tab-Group"].tap()
        hold(2.5)
        app.buttons["tab-Home"].tap()
        hold(6)
    }

    func testF05_TrophyReduced() {
        launch(["-ui-slow", "4", "-ui-reduce-motion", "YES"])
        hold(1.5)
        url("event?name=celebration.trophy")
        hold(6)
    }

    func testF06_GallerySlowConfetti() {
        launch(["-ui-slow", "1", "-ui-open", "gallery:motion"])
        hold(1.5)
        app.buttons["gallery-motion-confetti"].tap()
        hold(2.5)
        app.buttons["gallery-slow-4"].tap()
        app.buttons["gallery-motion-confetti"].tap()
        hold(12)
    }

    func testF07_OpenWorldElection() {
        launch(["-ui-slow", "4"])
        hold(1.5)
        url("open?route=world:election")
        hold(4)
    }

    func testF10_Segmented() {
        launch(["-ui-open", "gallery:components", "-ui-slow", "4"])
        hold(2.5)
        app.buttons["gallery-seg-1"].tap()
        hold(4)
    }

    func testF11_PrimaryPress() {
        launch(["-ui-open", "gallery:components", "-ui-slow", "4"])
        hold(2.5)
        app.buttons["gallery-primary-large"].tap()
        hold(4)
    }

    func testF12_ChartDraw() {
        launch(["-ui-open", "gallery:components", "-ui-slow", "4"])
        hold(2.5)
        app.buttons["gallery-replay-chart"].tap()
        hold(4)
    }

    func testF13_Hold() {
        launch(["-ui-open", "gallery:components", "-ui-slow", "1"])
        hold(2.5)
        app.buttons["gallery-hold-gold"].press(forDuration: 1.3)
        hold(6)
    }

    func testF28_TabKeepsPlace() {
        launch(["-ui-slow", "4", "-ui-open", "company:cafe"])
        hold(1.5)
        app.buttons["tab-Phone"].tap()
        hold(2.5)
        app.buttons["tab-Home"].tap()
        hold(4)
    }
}
