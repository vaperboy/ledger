import XCTest

final class PerfHitchTests: XCTestCase {

    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-showcase", "-showcase-rich", "-ui-no-tracking"]
        app.launch()
        XCTAssertTrue(app.buttons["next-day"].waitForExistence(timeout: 40))
    }

    private func options() -> XCTMeasureOptions {
        let o = XCTMeasureOptions()
        o.iterationCount = 3
        return o
    }

    private func open(_ route: String) {
        app.open(URL(string: "ledger://test/open?route=" + route)!)
    }

    private func closePopups() {
        for id in ["popup-close", "report-continue", "alert-continue", "outcome-ok", "moment-continue"] {
            let b = app.buttons[id]
            if b.exists && b.isHittable { b.tap() }
        }
    }

    private func leave() {
        var n = 0
        while n < 4 && app.buttons["back-button"].firstMatch.exists {
            let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.5))
            let far = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
            edge.press(forDuration: 0.05, thenDragTo: far)
            usleep(700_000)
            n += 1
        }
        open("home")
        usleep(500_000)
    }

    private func hitch(_ route: String, scrolls: Int = 2) {
        open("home")
        usleep(800_000)
        closePopups()
        var metrics: [XCTMetric] = [XCTOSSignpostMetric.navigationTransitionMetric, XCTOSSignpostMetric.scrollDecelerationMetric]
        if #available(iOS 26.0, *) { metrics.append(XCTHitchMetric(application: app)) }
        measure(metrics: metrics, options: options()) {
            open(route)
            usleep(1_200_000)
            for _ in 0..<scrolls { app.swipeUp(velocity: .fast) }
            for _ in 0..<scrolls { app.swipeDown(velocity: .fast) }
            usleep(400_000)
            leave()
        }
    }

    func testHitchCompanyOverview() { hitch("company:cafe") }
    func testHitchCompanyManage() { hitch("company:cafe:operations") }
    func testHitchMoreMenu() { hitch("phone") }
    func testHitchSettings() { hitch("app:settings") }
    func testHitchMarketplace() { hitch("app:marketplace") }
    func testHitchAirStay() { hitch("app:airStay") }
    func testHitchInbox() { hitch("app:inbox") }
    func testHitchGroup() { hitch("group") }
    func testHitchControlWardrobe() { hitch("shelf") }
    func testHitchControlStore() { hitch("store") }
}
