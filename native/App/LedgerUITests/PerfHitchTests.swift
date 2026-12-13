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
        o.iterationCount = 4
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
        while n < 6 {
            let back = app.buttons["back-button"].firstMatch
            guard back.exists && back.isHittable else { break }
            back.tap()
            usleep(600_000)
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
    func testHitchCompanyTeam() { hitch("company:cafe:staff") }
    func testHitchCompanyManage() { hitch("company:cafe:operations") }
    func testHitchCompanySales() { hitch("company:cafe:salesMarket") }
    func testHitchMoreMenu() { hitch("phone") }
    func testHitchSettings() { hitch("app:settings") }
    func testHitchNotebook() { hitch("app:desk") }
    func testHitchMarketplace() { hitch("app:marketplace") }
    func testHitchAirStay() { hitch("app:airStay") }
    func testHitchRankings() { hitch("app:rankings") }
    func testHitchInbox() { hitch("app:inbox") }
    func testHitchGroup() { hitch("group") }
    func testHitchControlWardrobe() { hitch("shelf") }
    func testHitchControlStore() { hitch("store") }
}
