import XCTest

final class PlaytestFilmTests: LoopTourCase {
    private enum StepKind { case scroll, navigate, other }

    private var stepNumber: Int = 0

    private var seededFlags: [String] { ["-showcase"] + SeededGame.flags + ["-ui-no-prompts"] }

    private func metrics(for kind: StepKind) -> [XCTMetric] {
        var list: [XCTMetric] = []
        if #available(iOS 26.0, *) { list.append(XCTHitchMetric(application: app)) }
        switch kind {
        case .scroll: list.append(XCTOSSignpostMetric.scrollDecelerationMetric)
        case .navigate: list.append(XCTOSSignpostMetric.navigationTransitionMetric)
        case .other: break
        }
        return list
    }

    private func step(_ name: String, kind: StepKind = .other, settle: TimeInterval = 0.6, _ body: @escaping () -> Void) {
        stepNumber += 1
        let label: String = String(format: "%02d %@", stepNumber, name)
        let options: XCTMeasureOptions = XCTMeasureOptions()
        options.iterationCount = 1
        let began: Date = Date()
        measure(metrics: metrics(for: kind), options: options) { body() }
        Thread.sleep(forTimeInterval: settle)
        let ended: Date = Date()
        note("STEP \(label) | start \(String(format: "%.3f", began.timeIntervalSince1970)) | end \(String(format: "%.3f", ended.timeIntervalSince1970)) | \(text(ended.timeIntervalSince(began)))")
        shot("step-\(label)")
    }

    private func pause(_ s: TimeInterval) { Thread.sleep(forTimeInterval: s) }

    @discardableResult
    private func tap(_ id: String, wait: TimeInterval = 3) -> Bool {
        let b: XCUIElement = app.buttons[id].firstMatch
        guard b.waitForExistence(timeout: wait), b.isHittable else { return false }
        b.tap()
        return true
    }

    private func tapLabel(_ label: String, wait: TimeInterval = 2) -> Bool {
        let b: XCUIElement = app.buttons[label].firstMatch
        guard b.waitForExistence(timeout: wait), b.isHittable else { return false }
        b.tap()
        return true
    }

    private func goBack() {
        if tap("back-button", wait: 1.5) { return }
        if tap("popup-close", wait: 0.3) { return }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
    }

    private func backToRoot() {
        clearAttention()
        app.leaveToRoot(tries: 8)
    }

    private func scrollDownAndUp(times: Int = 2, fast: Bool = false) {
        for _ in 0..<times { fast ? app.swipeUp(velocity: .fast) : app.swipeUp() }
        for _ in 0..<times { fast ? app.swipeDown(velocity: .fast) : app.swipeDown() }
    }

    private func goTab(_ title: String) -> Bool { tap("tab-\(title)", wait: 2) }

    private func advanceOneDay() {
        if !element("next-day").exists { _ = tap("tab-Home", wait: 1) }
        guard tap("next-day", wait: 3) else { return }
        let report: XCUIElement = element("day-report")
        _ = report.waitForExistence(timeout: 12)
        pause(1.2)
        _ = tap("report-continue", wait: 2)
        pause(0.5)
        clearAttention()
    }

    private func answerMoveIfAny() {
        let option: XCUIElement = app.buttons["home-decision-option-0"]
        if option.waitForExistence(timeout: 1.5), option.isHittable { option.tap(); pause(0.6) }
    }

    func testPlaytest15Minutes() {
        playFirstMinutes()
        relaunchSeeded()
        playHomeFirst()
        playDays()
        playCompanyOwnerPath()
        playMoreTiles()
        playRankingsTopThree()
        playInboxDecision()
        playGroup()
        playWardrobe()
        playStore()
        playAllTabs()
        playRapid()
        note("PLAYTEST DONE steps \(stepNumber)")
    }

    private func playFirstMinutes() {
        note("PHASE fresh-start \(String(format: "%.3f", Date().timeIntervalSince1970))")
        foundFirstCompany()
        guard reachHome() != nil else { return }
        clearAttention()
        step("home after founding, scroll", kind: .scroll) { self.scrollDownAndUp(times: 1) }
        step("fresh: open Build tab", kind: .navigate) { _ = self.goTab("Build") }
        step("fresh: open Group tab (locked)", kind: .navigate) { _ = self.goTab("Group") }
        step("fresh: open Store tab (locked)", kind: .navigate) { _ = self.goTab("Store") }
        step("fresh: open Phone tab (locked)", kind: .navigate) { _ = self.goTab("Phone") }
        step("fresh: back to Home", kind: .navigate) { _ = self.goTab("Home") }
        for number in 1...3 {
            step("fresh: day \(number) answer and next day") {
                self.answerMoveIfAny()
                if self.tap("next-day", wait: 3) {
                    _ = self.element("day-report").waitForExistence(timeout: 12)
                    self.pause(1.2)
                    _ = self.tap("report-continue", wait: 2)
                    self.pause(0.5)
                    self.clearAttention()
                }
            }
        }
    }

    private func relaunchSeeded() {
        note("PHASE seeded-relaunch \(String(format: "%.3f", Date().timeIntervalSince1970))")
        app.terminate()
        app.launchArguments = seededFlags
        app.launch()
        _ = element("next-day").waitForExistence(timeout: 120)
        pause(2)
        clearAttention()
        shot("seeded-home")
    }

    private func playAllTabs() {
        for title in ["Build", "Group", "Phone", "Store", "Home"] {
            step("tab \(title) open", kind: .navigate, settle: 1.2) { _ = self.goTab(title) }
            if title != "Home" && title != "Phone" && title != "Store" {
                step("tab \(title) scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
            }
        }
        step("tabs quick cycle x12", kind: .navigate, settle: 1) {
            let order: [String] = ["Build", "Group", "Phone", "Store", "Home", "Phone", "Build", "Store", "Group", "Home", "Store", "Phone"]
            for title in order { _ = self.goTab(title); self.pause(0.15) }
        }
        backToRoot()
    }

    private func playStore() {
        _ = goTab("Store")
        pause(1)
        step("store front scroll", kind: .scroll) { self.scrollDownAndUp(times: 3) }
        step("store part Boxes", kind: .navigate) { _ = self.tapLabel("Boxes") }
        step("store boxes scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        step("store part Gold", kind: .navigate) { _ = self.tapLabel("Gold") }
        step("store part Cosmetics", kind: .navigate) { _ = self.tapLabel("Cosmetics") }
        step("store cosmetics scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        step("store part Plans", kind: .navigate) { _ = self.tapLabel("Plans") }
        step("store plans scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        step("store part Featured", kind: .navigate) { _ = self.tapLabel("Featured") }
        step("store open free box", settle: 1) {
            if self.tap("store-stock-free", wait: 3) { _ = self.tap("box-open", wait: 3) }
        }
        step("store free box reveal wait", settle: 0.2) { _ = self.element("box-done").waitForExistence(timeout: 14) }
        step("store free box done") { _ = self.tap("box-done", wait: 2) }
        step("store open all boxes", settle: 1) { _ = self.tap("store-open-all", wait: 4) }
        step("store open all reveal wait", settle: 0.2) { _ = self.element("box-done").waitForExistence(timeout: 30) }
        step("store open all done") { _ = self.tap("box-done", wait: 2) }
        backToRoot()
    }

    private func playRapid() {
        _ = goTab("Home")
        let company: XCUIElement = buttons(prefix: "home-company-").firstMatch
        step("rapid: company open and back x8", kind: .navigate, settle: 1) {
            for _ in 0..<8 {
                if company.waitForExistence(timeout: 1.5), company.isHittable { company.tap() }
                self.pause(0.25)
                self.goBack()
                self.pause(0.25)
            }
        }
        step("rapid: phone app open and back x8", kind: .navigate, settle: 1) {
            _ = self.goTab("Phone")
            for _ in 0..<8 {
                let first: XCUIElement = self.buttons(prefix: "phone-app-").firstMatch
                if first.waitForExistence(timeout: 1.5), first.isHittable { first.tap() }
                self.pause(0.2)
                self.goBack()
                self.pause(0.2)
            }
        }
        step("rapid: swipe back from edge x6", kind: .navigate, settle: 1) {
            _ = self.goTab("Home")
            for _ in 0..<6 {
                if company.waitForExistence(timeout: 1.5), company.isHittable { company.tap() }
                self.pause(0.35)
                self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)).press(forDuration: 0.05, thenDragTo: self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
                self.pause(0.35)
            }
        }
        backToRoot()
    }

    private func playHomeFirst() {
        step("home scroll slow", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        step("home scroll fast flick", kind: .scroll) { self.scrollDownAndUp(times: 3, fast: true) }
        step("home pull down", kind: .scroll) {
            let top: XCUICoordinate = self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            top.press(forDuration: 0.05, thenDragTo: self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
        }
        step("home open profit card region") { _ = self.tap("home-profit", wait: 1.5) }
        clearAttention()
    }

    private func playDays() {
        for number in 1...4 {
            step("day \(number) advance, report open", settle: 0.2) {
                self.answerMoveIfAny()
                if !self.element("next-day").exists { _ = self.tap("tab-Home", wait: 1) }
                _ = self.tap("next-day", wait: 3)
                _ = self.element("day-report").waitForExistence(timeout: 12)
            }
            step("day \(number) report scroll", kind: .scroll) { self.scrollDownAndUp(times: 1) }
            step("day \(number) report close", settle: 1) {
                _ = self.tap("report-continue", wait: 2)
                self.clearAttention()
            }
        }
    }

    private func playCompanyOwnerPath() {
        _ = goTab("Home")
        let company: XCUIElement = buttons(prefix: "home-company-").firstMatch
        guard company.waitForExistence(timeout: 4) else { note("no company row on home"); return }
        step("company open", kind: .navigate, settle: 1.2) { company.tap() }
        step("company scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        for section in ["Sales", "Team", "Work", "Manage", "Results", "Marketing", "Customers", "Market", "Growth"] {
            step("company \(section) open", kind: .navigate, settle: 1) { _ = self.tapLabel(section, wait: 1.5) }
            step("company \(section) scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
            if section == "Team" { playHire() }
            if section == "Manage" { playEquipment() }
        }
        step("company Sell company sheet open", kind: .navigate, settle: 1.2) {
            for _ in 0..<6 {
                if self.tapLabel("Sell company", wait: 0.5) { break }
                self.app.swipeUp()
            }
        }
        step("company Sell company sheet scroll", kind: .scroll) { self.scrollDownAndUp(times: 1) }
        step("company Sell company sheet close") { _ = self.tap("popup-close", wait: 1); self.goBack() }
        step("company back to Home", kind: .navigate) { self.goBack() }
        backToRoot()
    }

    private func playHire() {
        step("team Hire open", kind: .navigate, settle: 1.2) { _ = self.tap("team-hire-workers", wait: 2) }
        step("team Hire scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        step("team Hire pick role", kind: .navigate, settle: 1) {
            let role: XCUIElement = self.buttons(prefix: "hire-role-").firstMatch
            if role.waitForExistence(timeout: 2) { role.tap() }
        }
        step("team Hire applicant open", kind: .navigate, settle: 1) {
            let a: XCUIElement = self.buttons(prefix: "hire-applicant-").firstMatch
            if a.waitForExistence(timeout: 2) { a.tap() }
        }
        step("team Hire back", kind: .navigate) { self.goBack() }
        step("team Hire back again", kind: .navigate) { self.goBack() }
    }

    private func playEquipment() {
        step("manage Equipment tile open", kind: .navigate, settle: 1.2) { _ = self.tapLabel("Equipment", wait: 2) }
        step("manage Equipment scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        step("manage Equipment back", kind: .navigate) { self.goBack() }
    }

    private func playMoreTiles() {
        _ = goTab("Home")
        step("home More button", kind: .navigate, settle: 1.2) { _ = self.tap("home-more", wait: 2) }
        pause(0.5)
        let ids: [String] = identifiers(buttons(prefix: "phone-app-"))
        note("more tiles found: \(ids.joined(separator: ","))")
        step("more menu scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        for id in ids.prefix(14) {
            let name: String = String(id.dropFirst("phone-app-".count))
            step("more tile \(name) open", kind: .navigate, settle: 1.2) {
                if !self.app.buttons[id].exists { _ = self.goTab("Phone") }
                _ = self.tap(id, wait: 2)
            }
            step("more tile \(name) scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
            step("more tile \(name) back", kind: .navigate) { self.goBack() }
            clearAttention()
            if !app.buttons[id].exists { _ = goTab("Phone"); pause(0.5) }
        }
        step("more menu return to Home", kind: .navigate) { _ = self.goTab("Home") }
        backToRoot()
    }

    private func playRankingsTopThree() {
        _ = goTab("Phone")
        _ = tap("phone-app-Rankings", wait: 2)
        pause(1)
        for rank in 1...3 {
            step("rankings top \(rank) open profile", kind: .navigate, settle: 1.2) { _ = self.tap("board-row-\(rank)", wait: 2) }
            step("rankings top \(rank) profile scroll", kind: .scroll) { self.scrollDownAndUp(times: 1) }
            step("rankings top \(rank) profile back", kind: .navigate) { self.goBack() }
        }
        for scope in ["city", "country", "global"] {
            step("rankings scope \(scope)") { _ = self.tap("board-scope-\(scope)", wait: 1.5) }
        }
        backToRoot()
    }

    private func playInboxDecision() {
        _ = goTab("Home")
        step("inbox open via bell", kind: .navigate, settle: 1.2) { _ = self.tap("home-bell", wait: 2) }
        step("inbox scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        step("inbox decision answer", settle: 1) {
            let option: XCUIElement = self.app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'decision-option-'")).firstMatch
            if option.waitForExistence(timeout: 2) { option.tap() }
        }
        step("inbox back", kind: .navigate) { self.goBack() }
        backToRoot()
    }

    private func playGroup() {
        step("group tab open", kind: .navigate, settle: 1.2) { _ = self.goTab("Group") }
        step("group scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        step("group company open", kind: .navigate, settle: 1.2) {
            if !self.tap("group-open-company", wait: 1.5) {
                let row: XCUIElement = self.app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'group-expand-' OR identifier BEGINSWITH 'groups-row-'")).firstMatch
                if row.waitForExistence(timeout: 2) { row.tap() }
            }
        }
        step("group company scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        step("group company back", kind: .navigate) { self.goBack() }
        backToRoot()
    }

    private func playWardrobe() {
        _ = goTab("Home")
        step("profile open via avatar", kind: .navigate, settle: 1.2) { _ = self.tap("home-profile", wait: 2) }
        step("profile scroll", kind: .scroll) { self.scrollDownAndUp(times: 2) }
        step("wardrobe open", kind: .navigate, settle: 1.2) { _ = self.tap("profile-customise", wait: 2) }
        for part in ["You", "App", "Businesses", "Settings", "You"] {
            step("wardrobe tab \(part)", settle: 1) { _ = self.tapLabel(part, wait: 1.5) }
            step("wardrobe tab \(part) scroll", kind: .scroll) { self.scrollDownAndUp(times: 1) }
        }
        step("wardrobe back", kind: .navigate) { self.goBack() }
        step("profile back", kind: .navigate) { self.goBack() }
        backToRoot()
    }
}
