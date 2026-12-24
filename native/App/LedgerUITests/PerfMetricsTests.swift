import XCTest

final class PerfMetricsTests: XCTestCase {

    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 600
    }

    private func options() -> XCTMeasureOptions {
        let o = XCTMeasureOptions()
        o.iterationCount = 5
        return o
    }

    private func signpost(_ name: String) -> XCTOSSignpostMetric {
        XCTOSSignpostMetric(subsystem: "Ledger", category: "Perf", name: name)
    }

    private func launch(_ arguments: [String], calm: Bool = true) {
        app = XCUIApplication()
        app.launchArguments = arguments + ["-ui-no-tracking", "-ui-watchdog"] + (calm ? ["-ui-calm"] : [])
        app.launch()
    }

    private func pressCentre(of element: XCUIElement) {
        settleFrame(of: element)
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func settleFrame(of element: XCUIElement) {
        var last: CGRect = .null
        for _ in 0..<20 where element.exists && element.frame != last {
            last = element.frame
            Thread.sleep(forTimeInterval: 0.2)
        }
    }

    private func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval = 10) {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND hittable == true"), object: element)
        guard XCTWaiter.wait(for: [ready], timeout: timeout) != .completed else { return }
        XCTFail("\(element) cannot be tapped, exists \(element.exists), frame \(element.exists ? element.frame : .zero), screen \(app.frame), \(probe())")
        print("SCREEN AT FAILURE\n\(app.debugDescription)")
    }

    private func probe() -> String {
        let element = app.descendants(matching: .any)["event-probe"].firstMatch
        return element.exists ? element.label : "no event probe on screen"
    }

    func testA0_FirstStart() {
        launch(["-showcase"])
        waitForHome()
    }

    private func waitForHome() {
        let next = app.buttons["next-day"]
        XCTAssertTrue(next.waitForExistence(timeout: 30))
    }

    private static let answerLimit: TimeInterval = 15

    private func answers(_ element: XCUIElement, within limit: TimeInterval = PerfMetricsTests.answerLimit) -> Bool {
        let start = Date()
        let there = element.exists
        let took = Date().timeIntervalSince(start)
        XCTAssertLessThan(took, limit, "the app took \(Int(took)) s to answer a query")
        return there
    }

    private func dismissPopup() {
        for id in ["popup-close", "report-continue", "alert-continue", "alarm-choice-0", "outcome-ok", "moment-continue"] {
            let b = app.buttons[id]
            if answers(b) && b.isHittable { b.tap(); return }
        }
    }

    private func clearMoments() {
        let go = app.buttons["moment-continue"]
        for _ in 0..<24 {
            guard go.waitForExistence(timeout: 3) else { return }
            if answers(go) { go.tap() }
        }
        XCTFail("moments never ended")
    }

    private func firstCompany() -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch
    }

    private func tapShown(_ id: String) -> Bool {
        let matches = app.buttons.matching(identifier: id)
        for i in 0..<matches.count {
            let button = matches.element(boundBy: i)
            if button.isHittable {
                button.tap()
                return true
            }
        }
        return false
    }

    private func goBack() {
        if tapShown("phone-home-button") || tapShown("back-button") { return }
        app.swipeRight()
    }

    func testMomentAnswers() {
        launch(["-showcase", "-ui-coach-off", "-ui-no-prompts", "-ui-event", "celebration.rank", "-ui-event-delay", "1"], calm: false)
        let go = app.buttons["moment-continue"]
        XCTAssertTrue(go.waitForExistence(timeout: 60))
        for _ in 0..<3 { XCTAssertTrue(answers(go, within: 5), "Continue is not there") }
        clearMoments()
        XCTAssertFalse(go.exists)
        let next = app.buttons["next-day"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertTrue(next.isHittable, "Continue did not lead back to Home")
    }

    func testDayAdvance() {
        launch(["-showcase", "-showcase-rich"])
        waitForHome()
        clearMoments()
        measure(metrics: [signpost("DayAdvance"), signpost("DayCompute"), signpost("DayApply")], options: options()) {
            app.buttons["next-day"].tap()
            let deadline = Date().addingTimeInterval(20)
            while Date() < deadline {
                dismissPopup()
                if answers(app.buttons["next-day"]) && app.buttons["next-day"].label == "Next day" { break }
                usleep(100_000)
            }
        }
    }

    func testCompanyPush() {
        launch(["-showcase", "-showcase-rich"])
        waitForHome()
        clearMoments()
        measure(metrics: [signpost("ScreenOpen"), XCTOSSignpostMetric.navigationTransitionMetric], options: options()) {
            firstCompany().tap()
            goBack()
        }
    }

    func testOpenApp() {
        launch(["-showcase", "-showcase-rich"])
        waitForHome()
        clearMoments()
        app.buttons["tab-Phone"].tap()
        XCTAssertTrue(app.buttons["phone-app-Bank"].waitForExistence(timeout: 10))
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
        clearMoments()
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
        clearMoments()
        firstCompany().tap()
        let manage = app.buttons["company-tab-manage"]
        XCTAssertTrue(manage.waitForExistence(timeout: 10))
        measure(metrics: [XCTClockMetric(), XCTCPUMetric(application: app)], options: options()) {
            for id in ["company-tab-manage", "company-tab-team", "company-tab-results", "company-tab-dashboard"] {
                let tab = app.buttons[id]
                if tab.exists { tab.tap() }
            }
        }
    }

    func testGroupSectionSwitchManyBusinesses() {
        launch(Self.manyBusinesses)
        waitForHome()
        clearMoments()
        app.buttons["tab-Group"].tap()
        let people = app.buttons["group-home-tab-People"]
        XCTAssertTrue(people.waitForExistence(timeout: 10))
        measure(metrics: [XCTClockMetric(), XCTCPUMetric(application: app)], options: options()) {
            people.tap()
            app.buttons["back-button"].tap()
        }
    }

    private static let threeBusinesses = ["-showcase", "-showcase-rich", "-showcase-unlock-all", "-showcase-level", "30"]

    private func measureTaps(tab: String?, _ ids: [String]) {
        launch(Self.threeBusinesses)
        waitForHome()
        clearMoments()
        if let tab { app.buttons["tab-" + tab].tap() } else { firstCompany().tap() }
        XCTAssertTrue(app.buttons[ids[0]].waitForExistence(timeout: 10))
        measure(metrics: [XCTClockMetric(), XCTCPUMetric(application: app)], options: options()) {
            for id in ids where app.buttons[id].exists { app.buttons[id].tap() }
        }
    }

    func testCompanySectionSwitchThreeBusinesses() {
        measureTaps(tab: nil, ["company-tab-manage", "company-tab-team", "company-tab-manage", "company-tab-sales", "company-tab-results", "company-tab-dashboard"])
    }

    func testGroupSectionSwitchThreeBusinesses() {
        measureTaps(tab: "Group", ["group-home-tab-People", "back-button"])
    }

    func testPhoneAppsOpenThreeBusinesses() {
        launch(Self.threeBusinesses)
        waitForHome()
        clearMoments()
        app.buttons["tab-Phone"].tap()
        XCTAssertTrue(app.buttons["phone-app-Bank"].waitForExistence(timeout: 10))
        measure(metrics: [signpost("ScreenOpen"), XCTClockMetric(), XCTCPUMetric(application: app)], options: options()) {
            for title in ["Bank", "Invest", "Marketplace", "Inbox"] where app.buttons["phone-app-" + title].exists {
                app.buttons["phone-app-" + title].tap()
                goBack()
            }
        }
    }

    func testMainTabSwitchThreeBusinesses() {
        launch(Self.threeBusinesses)
        waitForHome()
        clearMoments()
        measure(metrics: [XCTClockMetric(), XCTCPUMetric(application: app)], options: options()) {
            for title in ["Build", "Group", "Phone", "Store", "Home"] where app.buttons["tab-" + title].exists {
                app.buttons["tab-" + title].tap()
            }
        }
    }

    private func navLine() -> [String] {
        app.descendants(matching: .any)["nav-meter"].firstMatch.label.components(separatedBy: ";")
    }

    private func navigate(_ first: inout [Double], _ hitch: inout [Double], _ step: () -> Void) {
        let before: String = navLine().first ?? ""
        step()
        Thread.sleep(forTimeInterval: 1.4)
        let after: [String] = navLine()
        guard after.count == 4, after[0] != before, let f = Double(after[2]), let h = Double(after[3]) else {
            XCTFail("the move was not measured: \(after)")
            return
        }
        first.append(f)
        hitch.append(h)
    }

    private func report(_ name: String, _ first: [Double], _ hitch: [Double]) {
        guard !first.isEmpty, !hitch.isEmpty else { return XCTFail("nothing was measured for " + name) }
        let frame: Double = first.reduce(0, +) / Double(first.count)
        let lost: Double = hitch.reduce(0, +) / Double(hitch.count)
        print("measured [FirstFrame \(name), ms] average: \(String(format: "%.2f", frame))")
        print("measured [HitchRatio \(name), ms per s] average: \(String(format: "%.2f", lost))")
    }

    private func openForMoves() {
        launch(Self.threeBusinesses + ["-ui-perf", "-ui-coach-off", "-ui-no-prompts"], calm: false)
        waitForHome()
        clearMoments()
    }

    private func measureMoves(there: String, back: () -> Void, thereName: String, backName: String, element: () -> XCUIElement) {
        var thereFirst: [Double] = [], thereHitch: [Double] = [], backFirst: [Double] = [], backHitch: [Double] = []
        for _ in 0..<6 {
            let target: XCUIElement = element()
            XCTAssertTrue(target.waitForExistence(timeout: 10), there)
            navigate(&thereFirst, &thereHitch) { target.tap() }
            navigate(&backFirst, &backHitch) { back() }
        }
        report(thereName, thereFirst, thereHitch)
        report(backName, backFirst, backHitch)
    }

    func testMoveTabSlide() {
        openForMoves()
        var first: [Double] = [], hitch: [Double] = []
        for _ in 0..<3 {
            for title in ["Group", "Phone", "Build", "Home"] {
                let tab = app.buttons["tab-" + title]
                XCTAssertTrue(tab.waitForExistence(timeout: 10), title)
                navigate(&first, &hitch) { tab.tap() }
            }
        }
        report("tabSlide", first, hitch)
    }

    func testMoveAppOpen() {
        openForMoves()
        app.buttons["tab-Phone"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        measureMoves(there: "Bank", back: { self.goBack() }, thereName: "appOpen", backName: "appClose") { self.app.buttons["phone-app-Bank"] }
    }

    func testMovePushPop() {
        openForMoves()
        measureMoves(there: "company", back: { self.goBack() }, thereName: "push", backName: "pop") { self.firstCompany() }
    }

    func testMoveSubTab() {
        openForMoves()
        firstCompany().tap()
        Thread.sleep(forTimeInterval: 1.5)
        measureMoves(there: "Manage", back: { self.app.buttons["company-tab-dashboard"].tap() }, thereName: "subTabThere", backName: "subTabBack") { self.app.buttons["company-tab-manage"] }
    }

    func testRosterScroll() {
        launch(["-showcase", "-showcase-rich"])
        waitForHome()
        clearMoments()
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
        clearMoments()
        measure(metrics: [XCTOSSignpostMetric.scrollDecelerationMetric], options: options()) {
            for _ in 0..<3 { app.swipeUp() }
            for _ in 0..<3 { app.swipeDown() }
        }
    }

    func testPopup() {
        launch(["-showcase", "-popupGallery", "-ui-probe"])
        let open = app.buttons["gallery-confirm-spend"]
        XCTAssertTrue(open.waitForExistence(timeout: 30))
        clearMoments()
        measure(metrics: [signpost("PopupShow")], options: options()) {
            open.tap()
            let cancel = app.buttons["confirm-cancel"]
            XCTAssertTrue(cancel.waitForExistence(timeout: 10), "the pop-up did not open")
            pressCentre(of: cancel)
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 10), "the pop-up did not close")
            waitUntilHittable(open)
        }
    }

    func testLaunch() {
        launch(["-seedSave"], calm: false)
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true), signpost("Launch")], options: options()) {
            app.launch()
        }
    }
}
