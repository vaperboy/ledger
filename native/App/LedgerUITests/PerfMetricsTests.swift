import XCTest

final class PerfMetricsTests: XCTestCase {

    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    private func options() -> XCTMeasureOptions {
        let o = XCTMeasureOptions()
        o.iterationCount = 5
        return o
    }

    private func signpost(_ name: String) -> XCTOSSignpostMetric {
        XCTOSSignpostMetric(subsystem: "Ledger", category: "Perf", name: name)
    }

    private func launch(_ arguments: [String]) {
        app = XCUIApplication()
        app.launchArguments = arguments + ["-ui-no-tracking"]
        app.launch()
    }

    private func waitForHome() {
        let next = app.buttons["next-day"]
        XCTAssertTrue(next.waitForExistence(timeout: 30))
    }

    private func dismissPopup() {
        for id in ["popup-close", "report-continue", "alert-continue", "outcome-ok", "moment-continue"] {
            let b = app.buttons[id]
            if b.exists && b.isHittable { b.tap(); return }
        }
    }

    private func firstCompany() -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch
    }

    private func goBack() {
        let back = app.navigationBars.buttons.firstMatch
        if back.exists { back.tap() } else { app.swipeRight() }
    }

    func testDayAdvance() {
        launch(["-showcase", "-showcase-rich"])
        waitForHome()
        measure(metrics: [signpost("DayAdvance"), signpost("DayCompute"), signpost("DayApply")], options: options()) {
            app.buttons["next-day"].tap()
            let deadline = Date().addingTimeInterval(20)
            while Date() < deadline {
                dismissPopup()
                if app.buttons["next-day"].exists && app.buttons["next-day"].label == "Next day" { break }
                usleep(100_000)
            }
        }
    }

    func testCompanyPush() {
        launch(["-showcase", "-showcase-rich"])
        waitForHome()
        measure(metrics: [signpost("ScreenOpen"), XCTOSSignpostMetric.navigationTransitionMetric], options: options()) {
            firstCompany().tap()
            goBack()
        }
    }

    func testOpenApp() {
        launch(["-showcase", "-showcase-rich"])
        waitForHome()
        app.buttons["tab-Phone"].tap()
        measure(metrics: [signpost("ScreenOpen")], options: options()) {
            app.buttons["phone-app-Bank"].tap()
            goBack()
        }
    }

    private static let manyBusinesses = ["-showcase", "-showcase-rich", "-showcase-unlock-all", "-showcase-level", "30", "-showcase-empire",
                                         "-showcase-trades", "barber,restaurant,bakery,cleaning,kiosk,boutique,hotel,pets,physio,drivsk"]

    private func openPhone() {
        launch(Self.manyBusinesses)
        waitForHome()
        app.buttons["tab-Phone"].tap()
    }

    private func measureOpening(_ title: String) {
        openPhone()
        let tile = app.buttons["phone-app-" + title]
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        measure(metrics: [signpost("ScreenOpen"), XCTOSSignpostMetric.navigationTransitionMetric, XCTClockMetric()], options: options()) {
            tile.tap()
            goBack()
        }
    }

    func testMarketplaceOpenManyBusinesses() { measureOpening("Marketplace") }

    func testInvestOpenManyBusinesses() { measureOpening("Invest") }

    func testBankOpenManyBusinesses() { measureOpening("Bank") }

    func testCompanySectionSwitchManyBusinesses() {
        launch(Self.manyBusinesses)
        waitForHome()
        firstCompany().tap()
        let team = app.buttons["company-tab-team"]
        XCTAssertTrue(team.waitForExistence(timeout: 10))
        measure(metrics: [XCTClockMetric(), XCTCPUMetric(application: app)], options: options()) {
            for id in ["company-tab-team", "company-tab-manage", "company-tab-results", "company-tab-dashboard"] {
                let tab = app.buttons[id]
                if tab.exists { tab.tap() }
            }
        }
    }

    func testGroupSectionSwitchManyBusinesses() {
        launch(Self.manyBusinesses)
        waitForHome()
        app.buttons["tab-Group"].tap()
        let people = app.buttons["group-home-tab-people"]
        XCTAssertTrue(people.waitForExistence(timeout: 10))
        measure(metrics: [XCTClockMetric(), XCTCPUMetric(application: app)], options: options()) {
            people.tap()
            app.buttons["group-home-tab-overview"].tap()
        }
    }

    func testRosterScroll() {
        launch(["-showcase", "-showcase-rich"])
        waitForHome()
        firstCompany().tap()
        let team = app.buttons["Team"]
        if team.waitForExistence(timeout: 5) { team.tap() }
        measure(metrics: [XCTOSSignpostMetric.scrollDecelerationMetric, signpost("ImageDecode"), signpost("AvatarFlatten")], options: options()) {
            for _ in 0..<3 { app.swipeUp() }
            for _ in 0..<3 { app.swipeDown() }
        }
    }

    func testHomeScroll() {
        launch(["-showcase", "-showcase-rich"])
        waitForHome()
        measure(metrics: [XCTOSSignpostMetric.scrollDecelerationMetric], options: options()) {
            for _ in 0..<3 { app.swipeUp() }
            for _ in 0..<3 { app.swipeDown() }
        }
    }

    func testPopup() {
        launch(["-popupGallery"])
        let buy = app.buttons["gallery-compact-buy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 30))
        measure(metrics: [signpost("PopupShow")], options: options()) {
            buy.tap()
            let cancel = app.buttons["Cancel"]
            if cancel.waitForExistence(timeout: 5) { cancel.tap() }
        }
    }

    func testLaunch() {
        launch(["-seedSave"])
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true), signpost("Launch")], options: options()) {
            app.launch()
        }
    }
}
