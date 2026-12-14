import XCTest

final class DeviceCheckTour: LoopTourCase {
    func testBakeryWeek() {
        found()
        guard reachHome() != nil else { return }
        settle()
        shot("10-home")
        for day in 1...3 { playOneDay(day) }
        company()
        customise()
        storePages()
        phonePages()
    }

    func testFoundingSteps() {
        _ = press("start-new", wait: 30)
        _ = press("terms-accept", wait: 3)
        pause(1.6)
        shot("step1-face")
        _ = press("avatar-continue")
        pause(1.6)
        shot("step2-name")
        _ = press("founder-next-name")
        pause(1.6)
        shot("step3-country")
        _ = pressScrolling("country-NO")
        _ = press("founder-next-country")
        pause(1.6)
        shot("step4-trade")
        for i in 1...3 {
            app.swipeUp(velocity: .slow)
            pause(0.8)
            shot("step4-trade-scroll\(i)")
        }
        for _ in 0..<4 { app.swipeDown(velocity: .fast) }
        pause(0.6)
        _ = pressScrolling("trade-bakery")
        _ = press("trade-open")
        pause(1.6)
        shot("step5-company")
        let field: XCUIElement = element("setup-company-name")
        if field.waitForExistence(timeout: 4) {
            let header: CGFloat = app.staticTexts["Step 5 of 6"].frame.maxY
            if field.frame.minY <= header { XCTFail("name field sits under the header on first appearance: \(field.frame)") }
        } else {
            XCTFail("company step controls missing")
        }
        field.tap()
        pause(1.2)
        shot("step5-company-keyboard")
        let next: XCUIElement = element("setup-next")
        if app.buttons["keyboard-done"].exists { XCTFail("a Done button floats over Next while typing the company name") }
        if !next.isHittable { XCTFail("Next is not tappable while the keyboard is up: \(next.frame)") }
        field.typeText("\n")
        pause(0.8)
        if app.keyboards.count > 0 { XCTFail("the return key did not close the keyboard") }
        shot("step5-company-keyboard-closed")
        _ = press("setup-next")
        pause(1.6)
        shot("step6-sign")
        if !element("setup-start").waitForExistence(timeout: 4) { XCTFail("sign step did not appear") }
    }

    private func press(_ id: String, wait: TimeInterval = 6) -> Bool {
        let e: XCUIElement = element(id)
        guard e.waitForExistence(timeout: wait) else {
            note("missing \(id)")
            return false
        }
        e.tap()
        return true
    }

    private func pressScrolling(_ id: String) -> Bool {
        for _ in 0..<8 {
            let e: XCUIElement = element(id)
            if e.exists && e.isHittable { e.tap(); return true }
            app.swipeUp(velocity: .slow)
            pause(0.4)
        }
        note("missing \(id)")
        return false
    }

    private func pause(_ s: TimeInterval) { Thread.sleep(forTimeInterval: s) }

    private func settle() {
        pause(0.8)
        clearAttention()
    }

    private func scrollShot(_ name: String) {
        shot(name)
        app.swipeUp(velocity: .slow)
        pause(0.6)
        shot(name + "-down")
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        pause(0.4)
    }

    private func found() {
        _ = press("start-new", wait: 30)
        _ = press("terms-accept", wait: 3)
        _ = press("avatar-continue")
        _ = press("founder-next-name")
        _ = pressScrolling("country-NO")
        _ = press("founder-next-country")
        shot("01-trades")
        _ = pressScrolling("trade-bakery")
        pause(2)
        shot("02-trade-chosen")
        app.swipeUp(velocity: .slow)
        pause(0.6)
        shot("03-trade-chosen-down")
        _ = press("trade-open")
        pause(0.8)
        let business: XCUIElement = app.staticTexts["Business customers"].firstMatch
        if business.waitForExistence(timeout: 4) { business.tap() }
        shot("04-company")
        _ = press("setup-next")
        pause(0.8)
        shot("05-sign")
        let sign: XCUIElement = app.buttons["setup-start"]
        if sign.waitForExistence(timeout: 8) { sign.press(forDuration: 1.6) }
        for (i, wait) in [1.0, 1.5, 2.0].enumerated() {
            pause(wait)
            shot("06-founding-\(i)")
        }
        _ = press("founding-continue", wait: 20)
    }

    private func playOneDay(_ day: Int) {
        settle()
        shot("2\(day)-day-before")
        if element("home-decision-option-0").exists {
            element("home-decision-option-0").tap()
            pause(0.8)
            shot("2\(day)-day-answered")
            clearAttention()
        }
        guard press("next-day") else { return }
        var last: TimeInterval = 0
        for t in [0.3, 1.2, 2.4, 4.0, 6.0] {
            pause(t - last)
            last = t
            shot("2\(day)-day-\(Int(t * 10))")
        }
    }

    private func company() {
        settle()
        let row: XCUIElement = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch
        guard row.waitForExistence(timeout: 6) else { return note("no company row") }
        row.tap()
        pause(1)
        for tab in ["dashboard", "team", "manage", "sales", "finances"] {
            guard press("company-tab-\(tab)") else { continue }
            pause(1)
            clearAttention()
            scrollShot("3-company-\(tab)")
        }
    }

    private func customise() {
        guard press("company-customise") else { return }
        pause(1)
        shot("40-customise")
        for part in ["name", "colour", "icon", "banner"] {
            if press("company-look-\(part)", wait: 3) {
                pause(0.6)
                shot("41-customise-\(part)")
            }
        }
        _ = press("back-button")
        pause(0.6)
        _ = press("back-button", wait: 2)
        pause(0.6)
    }

    private func storePages() {
        app.leaveToRoot()
        guard press("tab-Store") else { return }
        settle()
        scrollShot("50-store")
    }

    private func phonePages() {
        guard press("tab-Phone") else { return }
        settle()
        shot("60-phone")
        if press("phone-app-Insurance", wait: 3) {
            pause(1)
            clearAttention()
            scrollShot("61-insurance")
        }
        app.leaveToRoot()
        _ = press("tab-Home")
        pause(0.8)
        shot("70-home-end")
    }
}
