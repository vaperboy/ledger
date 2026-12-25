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
        _ = press("founder-start")
        pause(3)
        shot("step4-home-empty")
        _ = press("home-start-business", wait: 40)
        pause(1.6)
        shot("step5-trade")
        for i in 1...3 {
            app.swipeUp(velocity: .slow)
            pause(0.8)
            shot("step5-trade-scroll\(i)")
        }
        for _ in 0..<4 { app.swipeDown(velocity: .fast) }
        pause(0.6)
        _ = chooseFirstTrade()
        _ = press("new-company-start")
        app.leaveFoundingMap()
        pause(1.6)
        shot("step6-setup")
        _ = press("new-company-review")
        pause(1.0)
        let field: XCUIElement = element("new-company-name")
        if field.waitForExistence(timeout: 4) {
            field.tap()
            pause(1.2)
            shot("step6-setup-keyboard")
            let review: XCUIElement = element("new-company-review")
            if !review.isHittable { XCTFail("Review is not tappable while the keyboard is up: \(review.frame)") }
            field.typeText("\n")
            pause(0.8)
            if app.keyboards.count > 0 { XCTFail("the return key did not close the keyboard") }
            shot("step6-setup-keyboard-closed")
        } else {
            XCTFail("set-up step controls missing")
        }
        app.walkToFoundingSign()
        pause(1.6)
        shot("step7-sign")
        if !element("new-company-pay").waitForExistence(timeout: 4) { XCTFail("sign step did not appear") }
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
        _ = press("founder-start")
        _ = press("home-start-business", wait: 40)
        shot("01-trades")
        _ = chooseFirstTrade()
        pause(2)
        shot("02-trade-chosen")
        _ = press("new-company-start")
        app.leaveFoundingMap()
        pause(0.8)
        let business: XCUIElement = app.staticTexts["Business customers"].firstMatch
        if business.waitForExistence(timeout: 4) { business.tap() }
        shot("04-company")
        app.walkToFoundingSign()
        pause(0.8)
        shot("05-sign")
        _ = press("new-company-pay", wait: 8)
        for (i, wait) in [1.0, 1.5, 2.0].enumerated() {
            pause(wait)
            shot("06-founding-\(i)")
        }
        _ = press("founding-continue", wait: 20)
    }

    private func playOneDay(_ day: Int) {
        settle()
        shot("2\(day)-day-before")
        guard press("next-day") else { return }
        var last: TimeInterval = 0
        for t in [0.3, 1.2, 2.4, 4.0, 6.0] {
            pause(t - last)
            last = t
            shot("2\(day)-day-\(Int(t * 10))")
        }
        if element("report-continue").exists { element("report-continue").tap() }
        if element("home-decision-option-0").waitForExistence(timeout: 6) {
            element("home-decision-option-0").tap()
            pause(0.8)
            shot("2\(day)-day-answered")
            clearAttention()
        }
    }

    private func company() {
        settle()
        let row: XCUIElement = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch
        guard row.waitForExistence(timeout: 6) else { return note("no company row") }
        row.tap()
        pause(1)
        for tab in ["dashboard", "manage", "team", "sales", "results"] {
            if tab == "sales" { _ = press("company-tab-manage") }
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
        for part in ["colour", "icon", "banner", "name"] {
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
