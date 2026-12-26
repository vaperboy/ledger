import XCTest

final class MotionFilmTests: XCTestCase {
    var app: XCUIApplication!
    private var film = ""

    private var outDir: String { ProcessInfo.processInfo.environment["FILM_OUT"] ?? NSTemporaryDirectory() }

    override func setUp() {
        continueAfterFailure = true
    }

    private func write(_ line: String, to file: String) {
        let path = outDir + "/" + file
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        guard let h = FileHandle(forWritingAtPath: path) else { return }
        h.seekToEndOfFile()
        h.write(Data((line + "\n").utf8))
        try? h.close()
    }

    private func mark(_ name: String) {
        write("\(film)\t\(name)\t\(String(format: "%.3f", Date().timeIntervalSince1970))", to: "marks.tsv")
    }

    private func dump(_ name: String) {
        write(app.debugDescription, to: "tree-\(film)-\(name).txt")
    }

    private var playArguments: [String] {
        ScreenShotsTests.showcaseArguments.filter { $0 != "-ui-calm" } + ["-ui-coach-off", "-ui-no-prompts"]
    }

    private func start(_ name: String, _ arguments: [String]? = nil, home: Bool = true) {
        film = name
        app = XCUIApplication()
        app.launchArguments = arguments ?? playArguments
        app.launch()
        if home {
            XCTAssertTrue(app.buttons["next-day"].waitForExistence(timeout: 420), "Home not shown")
            pause(2)
            clearCards()
            pause(3)
        }
        mark("begin")
    }

    private func end() {
        pause(1.5)
        mark("end")
    }

    private func pause(_ s: Double) { Thread.sleep(forTimeInterval: s) }

    private func any(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func first(prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    @discardableResult
    private func tap(_ element: XCUIElement, _ label: String, wait: Double = 6, settle: Double = 1.5) -> Bool {
        guard element.waitForExistence(timeout: wait) else {
            mark("MISSING " + label)
            dump("missing-" + label.replacingOccurrences(of: " ", with: "-"))
            return false
        }
        if !element.isHittable {
            for _ in 0..<4 where !element.isHittable { app.swipeUp(velocity: .slow) }
        }
        mark("tap " + label)
        element.tap()
        pause(settle)
        return true
    }

    @discardableResult
    private func tap(_ id: String, wait: Double = 6, settle: Double = 1.5) -> Bool {
        tap(app.buttons[id].firstMatch, id, wait: wait, settle: settle)
    }

    private func back(settle: Double = 1.5) {
        tap(app.buttons["back-button"].firstMatch, "back-button", wait: 4, settle: settle)
    }

    private func clearCards() {
        for _ in 0..<8 {
            var closed = false
            for id in ["confirm-go", "alarm-choice-0", "moment-continue", "home-decision-option-0", "report-continue", "Later"] {
                let b = app.buttons[id].firstMatch
                if b.exists && b.isHittable { b.tap(); closed = true; pause(1) }
            }
            if !closed { return }
        }
    }

    func testA_NextDay() {
        start("a-nextday")
        for day in 1...3 {
            guard tap("next-day", settle: 0.2) else { break }
            guard any("day-report").waitForExistence(timeout: 30) else { mark("MISSING day-report"); break }
            mark("report \(day)")
            pause(2)
            tap("report-continue", settle: 5)
            for _ in 0..<4 where !app.buttons["next-day"].firstMatch.isHittable {
                let later = app.buttons["Decide later"].firstMatch
                if later.exists { later.tap() } else if app.buttons["back-button"].firstMatch.exists { app.buttons["back-button"].firstMatch.tap() }
                pause(2)
            }
            mark("home \(day)")
            clearCards()
            pause(1)
        }
        end()
    }

    func testB_Tabs() {
        start("b-tabs")
        for name in ["Map", "Group", "Home", "Phone", "Store", "Phone", "Home", "Group", "Map", "Home"] {
            tap("tab-" + name, settle: 1.6)
        }
        let centre = CGVector(dx: 0.5, dy: 0.5)
        func drag(_ from: String, _ to: String) {
            let a = app.buttons["tab-" + from].firstMatch
            let b = app.buttons["tab-" + to].firstMatch
            let start = a.exists ? a : app.buttons["next-day"].firstMatch
            let stop = b.exists ? b : app.buttons["next-day"].firstMatch
            mark("drag \(from) to \(to)")
            start.coordinate(withNormalizedOffset: centre).press(forDuration: 0.1, thenDragTo: stop.coordinate(withNormalizedOffset: centre), withVelocity: 180, thenHoldForDuration: 0.3)
            pause(2)
        }
        drag("Home", "Store")
        drag("Store", "Map")
        drag("Map", "Group")
        tap("tab-Home")
        end()
    }

    func testC1_GroupTabs() {
        start("c1-group", playArguments + ["-showcase-empire"])
        tap("tab-Group", settle: 2)
        dump("group")
        if tap(first(prefix: "group-entity-"), "group-entity", settle: 2) {
            dump("entity")
            for t in ["Boardroom", "Owners", "Overview"] { tap(app.buttons[t].firstMatch, "section " + t) }
            app.swipeLeft(); pause(1.5)
            app.swipeRight(); pause(1.5)
            back()
        }
        tap("tab-Home")
        end()
    }

    private func openPhoneApp(_ title: String) {
        tap("tab-Phone", settle: 2)
        tap("phone-app-" + title, settle: 2)
    }

    private func closeApp() {
        if app.buttons["back-button"].firstMatch.exists { back(settle: 2) } else { tap("phone-home-button", settle: 2) }
    }

    private func edgeSwipe() {
        mark("edge swipe")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.001, dy: 0.45)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.45)), withVelocity: .default, thenHoldForDuration: 0.1)
        pause(2)
    }

    func testK_HomeBank() {
        start("k-bank")
        tap("home-bank", settle: 2.5)
        closeApp()
        tap("home-bank", settle: 2.5)
        edgeSwipe()
        end()
    }

    func testL_MyLook() {
        start("l-look")
        openPhoneApp("Profile")
        tap(app.buttons["My look"].firstMatch, "my look", settle: 3)
        dump("my-look")
        edgeSwipe()
        tap(app.buttons["My look"].firstMatch, "my look", wait: 3, settle: 3)
        back(settle: 2)
        end()
    }

    func testM_EdgeSwipe() {
        start("m-swipe")
        func page(_ name: String, _ steps: [XCUIElement]) {
            mark("page " + name)
            for step in steps where !tap(step, name, wait: 6, settle: 2.5) { return }
            edgeSwipe()
            mark("after swipe " + name)
        }
        page("bank", [app.buttons["home-bank"].firstMatch])
        page("company", [first(prefix: "home-company-")])
        page("phone bank", [app.buttons["tab-Phone"].firstMatch, app.buttons["phone-app-Bank"].firstMatch])
        page("insurance", [app.buttons["phone-app-Insurance"].firstMatch])
        page("invest", [app.buttons["phone-app-Invest"].firstMatch])
        page("marketplace", [app.buttons["phone-app-Marketplace"].firstMatch])
        page("inbox", [app.buttons["phone-app-Inbox"].firstMatch])
        page("profile", [app.buttons["phone-app-Profile"].firstMatch])
        page("settings", [app.buttons["phone-app-Settings"].firstMatch])
        page("map records", [app.buttons["tab-Map"].firstMatch, app.buttons["build-overview-open"].firstMatch, app.buttons["city-records-open"].firstMatch])
        page("city picker", [app.buttons["tab-Map"].firstMatch, app.buttons["build-city"].firstMatch])
        end()
    }

    func testC2_PhoneSubTabs() {
        start("c2-phonetabs")
        openPhoneApp("Rankings")
        dump("rankings")
        tap("phone-tab-Reviews")
        tap(app.buttons["Rankings"].firstMatch, "rankings tab")
        closeApp()
        tap("phone-app-Inbox", settle: 2)
        dump("inbox")
        tap("phone-tab-News")
        tap("phone-tab-Inbox")
        closeApp()
        end()
    }

    func testC3_Marketplace() {
        start("c3-market")
        openPhoneApp("Marketplace")
        dump("market")
        let tabs = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'phone-tab-'"))
        let ids = tabs.allElementsBoundByIndex.map { $0.identifier }
        write(ids.joined(separator: ","), to: "market-tabs.txt")
        for id in ids.dropFirst() { tap(id) }
        for id in ids.reversed().dropFirst() { tap(id) }
        app.swipeLeft(); pause(1.5)
        app.swipeRight(); pause(1.5)
        closeApp()
        end()
    }

    func testC4_Auctions() {
        start("c4-auctions")
        openPhoneApp("Marketplace")
        tap("phone-tab-Auctions", settle: 2.5)
        dump("auctions")
        tap(app.buttons["Mine"].firstMatch, "Mine")
        tap(app.buttons["Live"].firstMatch, "Live")
        if tap(first(prefix: "auction-"), "auction card", settle: 2.5) {
            dump("auction-open")
            if app.buttons["popup-close"].firstMatch.exists { tap("popup-close") } else { back() }
        }
        closeApp()
        end()
    }

    func testC5_Profile() {
        start("c5-profile")
        openPhoneApp("Profile")
        dump("profile")
        tap("profile-tab-Records")
        tap("profile-tab-Profile")
        app.swipeUp(); pause(1.5)
        tap("profile-tab-Records")
        app.swipeUp(); pause(1.5)
        app.swipeDown(); pause(1.5)
        tap("profile-tab-Profile")
        closeApp()
        end()
    }

    func testD_PhoneApps() {
        start("d-apps")
        tap("tab-Phone", settle: 2)
        for title in ["Bank", "Insurance", "Settings", "Invest"] {
            tap("phone-app-" + title, settle: 2)
            closeApp()
        }
        end()
    }

    func testE_Company() {
        start("e-company")
        dump("home")
        if tap(first(prefix: "home-company-"), "home-company", settle: 2.5) {
            dump("company")
            app.swipeUp(); pause(1)
            app.swipeDown(); pause(1)
            back(settle: 2.5)
        }
        if tap(first(prefix: "home-company-"), "home-company", settle: 2.5) {
            mark("edge swipe back")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)), withVelocity: 300, thenHoldForDuration: 0.1)
            pause(2.5)
        }
        if tap(first(prefix: "home-company-"), "home-company", settle: 2.5) {
            for t in ["Manage", "Results", "Today"] { tap(app.buttons[t].firstMatch, "company tab " + t, settle: 2) }
            back(settle: 2)
        }
        end()
    }

    func testF_StoreBox() {
        start("f-box")
        tap("tab-Store", settle: 2.5)
        dump("store")
        if !tap(first(prefix: "store-box-"), "store-box", wait: 4, settle: 2) { tap("store-hero-open", settle: 2) }
        dump("box")
        tap("box-open", wait: 4, settle: 1)
        dump("opening")
        pause(6)
        dump("revealed")
        if app.buttons["box-done"].firstMatch.exists { tap("box-done", settle: 2) } else if app.buttons["box-keep"].firstMatch.exists { tap("box-keep", settle: 2) }
        end()
    }

    func testG_Map() {
        start("g-map")
        tap("tab-Map", settle: 3)
        dump("map")
        mark("pan")
        app.swipeLeft(velocity: .slow); pause(1.5)
        app.swipeUp(velocity: .slow); pause(1.5)
        for (x, y) in [(0.5, 0.45), (0.35, 0.55), (0.65, 0.4), (0.5, 0.62)] {
            mark("tap map \(x) \(y)")
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
            pause(2.5)
            if any("plot-continue").exists || any("build-buy-plot").exists || any("back-button").exists { break }
        }
        dump("map-card")
        if tap(app.buttons["See the place"].firstMatch, "see the place", wait: 3, settle: 2.5) { back(settle: 2) }
        if app.buttons["city-place-close"].firstMatch.exists { tap("city-place-close", settle: 2) }
        if app.buttons["back-button"].firstMatch.exists { back() }
        tap("city-place-list", settle: 2)
        dump("map-list")
        if app.buttons["back-button"].firstMatch.exists { back() } else { tap("build-show-map", wait: 2) }
        tap("tab-Map", settle: 2)
        mark("zoom out")
        app.pinch(withScale: 0.5, velocity: -1); pause(2)
        mark("zoom in")
        app.pinch(withScale: 2.0, velocity: 1); pause(2)
        dump("map-zoomed")
        end()
    }

    func testN_PlacePage() {
        start("n-place")
        tap("tab-Map", settle: 3)
        for (x, y) in [(0.5, 0.45), (0.35, 0.55), (0.65, 0.4), (0.5, 0.62), (0.3, 0.3), (0.7, 0.55), (0.45, 0.35), (0.25, 0.45), (0.75, 0.3), (0.6, 0.25)] {
            mark("tap map \(x) \(y)")
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
            pause(2)
            let plot = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Plot'")).firstMatch
            if !plot.exists && app.buttons["See the place"].firstMatch.exists { break }
            if app.buttons["city-place-close"].firstMatch.exists { tap("city-place-close", settle: 1) }
        }
        dump("place-card")
        if tap(app.buttons["See the place"].firstMatch, "see the place", wait: 3, settle: 10) { dump("place-page"); back(settle: 2) }
        end()
    }

    func testN_PlacePage() {
        start("n-place")
        tap("tab-Map", settle: 3)
        for (x, y) in [(0.5, 0.45), (0.35, 0.55), (0.65, 0.4), (0.5, 0.62), (0.3, 0.3), (0.7, 0.55), (0.45, 0.35), (0.25, 0.45), (0.75, 0.3), (0.6, 0.25)] {
            mark("tap map \(x) \(y)")
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
            pause(2)
            let plot = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Plot'")).firstMatch
            if !plot.exists && app.buttons["See the place"].firstMatch.exists { break }
            if app.buttons["city-place-close"].firstMatch.exists { tap("city-place-close", settle: 1) }
        }
        dump("place-card")
        if tap(app.buttons["See the place"].firstMatch, "see the place", wait: 3, settle: 10) { dump("place-page"); back(settle: 2) }
        end()
    }

    func testH_Founding() {
        start("h-founding")
        let tile = app.buttons["home-new-company"].firstMatch
        if !tile.exists { app.swipeUp(); pause(1) }
        let card = first(prefix: "home-company-")
        for _ in 0..<6 {
            if tile.exists && tile.frame.maxX <= app.frame.maxX { break }
            card.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: card.coordinate(withNormalizedOffset: CGVector(dx: -0.4, dy: 0.5)))
            pause(0.8)
        }
        tap("home-new-company", settle: 2.5)
        dump("trades")
        let trade = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'trade-' OR label CONTAINS[c] 'Bakery' OR label CONTAINS[c] 'Caf'")).firstMatch
        tap(trade, "trade", settle: 2)
        dump("trade-chosen")
        dump("setup")
        tap("new-company-start", settle: 2)
        dump("sign")
        mark("sign")
        app.signFounding()
        pause(1)
        tap("new-company-pay", settle: 1)
        pause(10)
        dump("opening-day")
        end()
    }

    func testI_Popups() {
        start("i-popups")
        openPhoneApp("Profile")
        dump("profile")
        for _ in 0..<5 where !app.buttons["profile-plan"].firstMatch.isHittable { app.swipeUp(); pause(0.6) }
        if tap("profile-plan", settle: 2.5) {
            dump("plan")
            if app.buttons["popup-close"].firstMatch.exists { tap("popup-close", settle: 2) } else { back(settle: 2) }
        }
        closeApp()
        tap("tab-Home")
        if tap(first(prefix: "home-company-"), "home-company", settle: 2.5) {
            app.buttons["Manage"].firstMatch.tap(); pause(2)
            for _ in 0..<5 where !app.buttons["company-close"].firstMatch.exists { app.swipeUp(); pause(0.6) }
            if tap("company-close", wait: 3, settle: 2) {
                dump("confirm")
                tap("confirm-cancel", wait: 4, settle: 2)
            }
        }
        end()
    }

    func testJ_Onboarding() {
        start("j-onboarding", ["-showcase", "-showcase-no-game", "-ui-no-prompts", "-ui-no-tracking"], home: false)
        pause(4)
        dump("start")
        tap("start-new", wait: 60, settle: 2)
        tap("terms-accept", wait: 4, settle: 2)
        dump("face")
        tap("avatar-continue", settle: 2)
        tap("founder-next-name", settle: 2)
        dump("country")
        if !tap("country-UK", wait: 4, settle: 1.5) { tap("country-NO", settle: 1.5) }
        tap("founder-start", settle: 3)
        pause(5)
        dump("home")
        end()
    }
}
