import XCTest

final class ScreenShotsTests: FeatureTourCase {
    static let seenFlags: [String] = ["firstRun.tour.group", "firstRun.tour.ventures", "firstRun.tour.phone", "firstRun.tour.custom", "firstRun.tour.company",
                                      "firstRun.appHelp.bank", "firstRun.appHelp.market", "firstRun.appHelp.atlas", "firstRun.appHelp.inbox", "firstRun.appHelp.news",
                                      "firstRun.appHelp.competition", "firstRun.appHelp.techPro", "firstRun.appHelp.airStay", "firstRun.appHelp.luxury",
                                      "firstRun.appHelp.marketplace", "firstRun.appHelp.auctions"]
    static let coachIDs: [String] = ["coach-skip"]
    static let closeFirst: [String] = ["report-continue", "daily-continue", "review-later", "purchase-notice-dismiss"]

    // The showcase game with every first-visit coach tour marked as seen, so the screens are not dimmed.
    // The key and value pairs come first so the bare flags after them cannot be read as a value.
    static var showcaseArguments: [String] {
        var out: [String] = []
        for key in seenFlags {
            out.append("-" + key)
            out.append("YES")
        }
        // Level 25 opens every level feature, so late apps (Luxury, World, Desk, Startups) are reached too.
        return out + ["-showcase", "-showcase-rich", "-showcase-board", "-showcase-gold", "-showcase-level", "25", "-ui-calm"]
    }

    // Sets that need more of the app than the common showcase game: a signed-in stand-in service, the empire parts, the game over screen, the gallery.
    static func extraArguments(for letter: String) -> [String] {
        switch letter {
        case "I": return ["-ui-signed-in", "-mock-admin"]
        case "J": return ["-showcase-empire"]
        case "K": return ["-showcase-gameover"]
        case "L": return ["-ui-open", "gallery"]
        case "M": return []
        case "M2": return ["-showcase-level", "2"]
        case "N": return ["-ui-open", "gallery:type", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        case "O": return ["-ui-open", "gallery:surfaces", "-ui-flat-glass"]
        case "X": return ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        case "Y": return ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        default: return []
        }
    }

    // Outside the showcase the app signs up on the game server once the terms are accepted, so the first-run walk is opt-in.
    static var firstRunAllowed: Bool { ProcessInfo.processInfo.environment["SCREENS_FIRST_RUN"] == "1" }

    var letter: String = "X"
    var shotNumber: Int = 0
    var stopped: String?
    var keepCoach: Bool = false
    var appOpen: Bool = false
    var companyOpen: Bool = false

    override func setUp() {
        continueAfterFailure = true
        winCache = .zero
        smallTargets = [:]
        tappedTargets = []
        app = XCUIApplication()
        let fresh: Bool = name.contains("FirstLaunch")
        let test: String = name.components(separatedBy: " test").last.map { (t: String) -> String in String(t.prefix(while: { $0 != "_" })) } ?? "X"
        testDeadline = Date().addingTimeInterval(13 * 60)
        if fresh && !Self.firstRunAllowed { return }
        app.launchArguments = fresh ? [] : Self.showcaseArguments + Self.extraArguments(for: test)
        let began: Date = Date()
        app.launch()
        let launched: Int = Int(Date().timeIntervalSince(began))
        if !fresh {
            // The showcase game is simulated at launch, which is slow in a debug build.
            let home: Bool = reachHome(Self.launchWait)
            let took: Int = Int(Date().timeIntervalSince(began))
            let result: String = home ? "shown" : "not shown"
            remark("launch-" + test, "launch call \(launched) s, Home \(result) after \(took) s")
            if !home {
                stopped = "Home did not show within \(Int(Self.launchWait)) s of launch"
                keep(test + "00-launch-stuck")
                remark("stuck-" + test, launchDiag())
            }
        }
        // The time cap counts the screens, not the launch.
        testDeadline = Date().addingTimeInterval(13 * 60)
    }

    // The first launch of a run simulates the showcase game (about 300 s in a debug build); later launches read it back in seconds.
    static let launchWait: TimeInterval = 420

    func remark(_ label: String, _ text: String) {
        let a: XCTAttachment = XCTAttachment(string: text)
        a.name = "NOTE-" + label
        a.lifetime = .keepAlways
        add(a)
    }

    // What is on the screen when Home never came up: the app state and the first named elements.
    private func launchDiag() -> String {
        let hs: [Hit] = hits()
        let named: [Hit] = hs.filter { (h: Hit) -> Bool in h.type == .button || !h.id.isEmpty }
        let list: [String] = named.prefix(70).map { (h: Hit) -> String in h.id + "|" + String(h.label.prefix(28)) }
        return "state \(app.state.rawValue), \(hs.count) elements, popup \(popupUp()): " + list.joined(separator: ", ")
    }

    private func reachHome(_ limit: TimeInterval) -> Bool {
        let end: Date = Date().addingTimeInterval(limit)
        var home = false
        while Date() < end && !home {
            let later: XCUIElement = app.buttons["ambition-later"].firstMatch
            if later.exists { ctap(later); pause(1) } else if popupUp() { closePopup() }
            var closes = 0
            while closes < 10 && popupUp(1) { closePopup(); closes += 1 }
            if !popupUp() { _ = goTab("Home") }
            home = !popupUp() && homeVisible(3)
        }
        return home
    }

    func tag(_ name: String) -> String { letter + String(format: "%02d", shotNumber) + "-" + name }

    func keep(_ label: String) {
        let a: XCTAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = label
        a.lifetime = .keepAlways
        add(a)
    }

    func skipped(_ label: String, _ why: String) {
        let a: XCTAttachment = XCTAttachment(string: "SKIPPED " + label + ": " + why)
        a.name = "SKIPPED-" + label
        a.lifetime = .keepAlways
        add(a)
    }

    func ok(_ done: Bool, _ why: String) -> String? {
        if done { return nil }
        return why
    }

    // One numbered screen: reach returns nil when the screen is up, or the reason it could not be reached.
    @discardableResult
    func screen(_ name: String, settle: Double = 1.2, _ reach: () -> String?) -> Bool {
        shotNumber += 1
        let label: String = tag(name)
        if let why = stopped { skipped(label, why); return false }
        if Date() > testDeadline { skipped(label, "the time cap for this test was reached"); return false }
        if !keepCoach { skipCoach() }
        if let why = reach() { skipped(label, why); return false }
        pause(settle)
        if !keepCoach { skipCoach() }
        keep(label)
        return true
    }

    func act(_ body: () -> Void) {
        if stopped == nil && Date() <= testDeadline { body() }
    }

    func popup(_ name: String, _ reach: () -> String?) {
        screen(name) {
            if let why = reach() { return why }
            return ok(popupUp(3), "its popup did not open")
        }
        act { clearPopups() }
    }

    // A pushed page: it counts only when the screen changed, and Back is tapped afterwards only then.
    func page(_ name: String, _ reach: () -> String?) {
        let shown: Bool = screen(name) {
            let before: TourSig = signature()
            if let why = reach() { return why }
            pause(0.6)
            if popupUp() { return nil }
            let after: TourSig = signature()
            return ok(!before.same(after), "tapping it did not open a page")
        }
        act {
            if popupUp() { clearPopups() } else if shown { _ = tapBack(); pause(0.4) }
        }
    }

    func lower(_ name: String, on: Bool, why: String) {
        let shown: Bool = screen(name) {
            guard on else { return why }
            dragPage(-420)
            return nil
        }
        act { if shown { dragPage(420) } }
    }

    // A long page, one numbered shot per drag, then back to its top.
    func scrolled(_ name: String, on: Bool, why: String, pages: Int, step: CGFloat = 540) {
        var moved = 0
        for i in 0..<pages {
            let shown: Bool = screen(name + "-" + String(i + 2)) {
                guard on else { return why }
                dragPage(-step)
                return nil
            }
            if shown { moved += 1 }
        }
        act { for _ in 0..<moved { dragPage(step) } }
    }

    func skipCoach() {
        let q: XCUIElementQuery = app.buttons.matching(NSPredicate(format: "identifier IN %@", Self.coachIDs))
        let b: XCUIElement = q.firstMatch
        if b.exists, ctap(b) { pause(0.5) }
    }

    func clearPopups(_ limit: Int = 6) {
        var n = 0
        while n < limit && popupUp(n == 0 ? 0.6 : 1) {
            closePopup(prefer: Self.closeFirst)
            n += 1
        }
    }

    func openTab(_ title: String) -> Bool {
        clearPopups(4)
        let id: String = "tab-" + title
        guard let t = find(wait: 5, { (h: Hit) -> Bool in h.type == .button && h.id == id }) else { return false }
        touch(t)
        pause(0.6)
        return true
    }

    // Taps what the predicate finds, scrolling the page down a few times when it is below the fold.
    func seek(wait: TimeInterval = 2, drags: Int = 4, _ pred: (Hit) -> Bool) -> Bool {
        if tapWhere(wait: wait, pred) { return true }
        var moved = 0
        while moved < drags {
            dragPage(-360)
            moved += 1
            if tapWhere(wait: 0.2, pred) { return true }
        }
        for _ in 0..<moved { dragPage(360) }
        return false
    }

    func seekID(_ id: String, drags: Int = 4) -> Bool { seek(drags: drags) { (h: Hit) -> Bool in h.id == id } }

    // Scrolls until the element sits near the middle of the screen, then taps it: clear of the floating ad button
    // at the bottom right and of the title bar.
    func tapMid(_ id: String, drags: Int = 14) -> Bool {
        var n = 0
        var last: CGFloat = -1
        while n < drags + 6 {
            n += 1
            guard let h = find(wait: n == 1 ? 2 : 0.4, { (x: Hit) -> Bool in x.id == id }) else { dragPage(-360); continue }
            let w: CGRect = win()
            let off: CGFloat = h.frame.midY - w.midY
            // A page that does not scroll leaves the element where it is: tap it there if it is on screen.
            let stuck: Bool = abs(h.frame.midY - last) < 2
            if abs(off) < 160 || (stuck && h.frame.midY > w.minY + 60 && h.frame.midY < w.maxY - 90) { return touch(h) }
            last = h.frame.midY
            dragPage(off > 0 ? -min(420, off) : min(420, -off))
        }
        return false
    }

    // The Store from its top: leaving the tab and coming back rebuilds the page.
    func storeTop() -> Bool { goTab("Home") && goTab("Store") }
    func seekPrefix(_ prefix: String) -> Bool { seek { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix(prefix) } }
    func seekEnabled(_ id: String) -> Bool { seek { (h: Hit) -> Bool in h.type == .button && h.enabled && h.id == id } }
    func seekLabel(_ label: String) -> Bool { seek { (h: Hit) -> Bool in h.type == .button && h.label == label } }
    func seekLabelPrefix(_ prefix: String) -> Bool { seek { (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix(prefix) } }
    func seekText(_ text: String) -> Bool {
        seek { (h: Hit) -> Bool in (h.type == .button || h.type == .cell) && h.label.localizedCaseInsensitiveContains(text) }
    }

    // Taps a popup's own button where it stands: popup footers can sit lower than the tab bar.
    func pressButton(_ id: String, wait: TimeInterval = 2) -> Bool {
        let b: XCUIElement = button(id)
        guard b.waitForExistence(timeout: wait) else { return false }
        return ctap(b)
    }

    func buttonUp(prefix: String, wait: TimeInterval) -> Bool {
        let found: Hit? = find(wait: wait, { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix(prefix) })
        return found != nil
    }

    // Taps a button in a horizontal strip, dragging the strip sideways when the button is off the edge.
    func tapInStrip(_ id: String, stripPrefix: String) -> Bool {
        let w: CGRect = win()
        for i in 0..<6 {
            let wait: TimeInterval = i == 0 ? 2 : 0.4
            if let h = find(wait: wait, { (x: Hit) -> Bool in x.type == .button && x.id == id }), h.frame.minX >= w.minX - 1, h.frame.maxX <= w.maxX + 1 {
                touch(h)
                return true
            }
            guard let strip = find({ (x: Hit) -> Bool in x.type == .button && x.id.hasPrefix(stripPrefix) }) else { return false }
            let toLeft: Bool = i < 4
            let fromX: CGFloat = toLeft ? w.maxX - 40 : w.minX + 40
            let toX: CGFloat = toLeft ? w.minX + 60 : w.maxX - 60
            let o: XCUICoordinate = app.coordinate(withNormalizedOffset: .zero)
            let from: XCUICoordinate = o.withOffset(CGVector(dx: fromX, dy: strip.frame.midY))
            from.press(forDuration: 0.05, thenDragTo: o.withOffset(CGVector(dx: toX, dy: strip.frame.midY)))
            pause(0.5)
        }
        if let h = find({ (x: Hit) -> Bool in x.type == .button && x.id == id }) {
            touch(h)
            return true
        }
        return false
    }

    // Opens the n-th company row of the Home list, whatever the company is called. The row is first scrolled to the
    // middle of the screen, clear of the floating Next day bar.
    func openCompanyRow(_ n: Int) -> Bool {
        clearPopups()
        if !goTab("Home") { _ = tapBack(); _ = goTab("Home") }
        // A day report can come up as Home opens.
        if !has("home-companies-box", wait: 3) { clearPopups(); _ = goTab("Home") }
        guard has("home-companies-box", wait: 6) else {
            remark("company-home-\(n)", "no company list: " + hits().filter { (h: Hit) -> Bool in h.type == .button }.prefix(30).map { (h: Hit) -> String in h.id + "|" + h.label.prefix(18) }.joined(separator: ", "))
            return false
        }
        var tries = 0
        while tries < 4 {
            tries += 1
            let rows: [Hit] = companyRows()
            guard n < rows.count else {
                remark("company-row-\(n)", "\(rows.count) rows: " + rows.map { (h: Hit) -> String in String(h.label.prefix(20)) + "@\(Int(h.frame.midY))" }.joined(separator: ", "))
                return false
            }
            let off: CGFloat = rows[n].frame.midY - win().midY
            if abs(off) > 200 && tries < 4 { dragPage(off > 0 ? -min(420, off) : min(420, -off)); continue }
            touch(rows[n])
            break
        }
        pause(1)
        // A coach step can come up over the company page a moment after it opens: in the tutorial walk it is part of the
        // picture, elsewhere it is skipped.
        for _ in 0..<3 {
            if !keepCoach { skipCoach() }
            if has("company-tab-overview", wait: 3) || has("back-button") { return true }
            if keepCoach && find({ (h: Hit) -> Bool in Self.coachIDs.contains(h.id) }) != nil { return true }
        }
        remark("company-open-\(n)", "after the tap: " + hits().filter { (h: Hit) -> Bool in h.type == .button }.prefix(30).map { (h: Hit) -> String in h.id + "|" + h.label.prefix(18) }.joined(separator: ", "))
        return false
    }

    private func companyRows() -> [Hit] {
        let all: [Hit] = hits()
        var box: CGRect = .null
        for h in all where h.id == "home-companies-box" { box = box.union(h.frame) }
        let area: CGRect = box.insetBy(dx: -2, dy: -2)
        var rows: [Hit] = []
        for h in all where h.type == .button && (h.id.isEmpty || h.id == "home-companies-box") {
            if area.contains(CGPoint(x: h.frame.midX, y: h.frame.midY)) { rows.append(h) }
        }
        return rows.sorted { (a: Hit, b: Hit) -> Bool in a.frame.minY < b.frame.minY }
    }

    func when(_ on: Bool, off: String, _ why: String, _ body: () -> Bool) -> String? {
        guard on else { return off }
        return ok(body(), why)
    }

    func inCompany(_ why: String, _ body: () -> Bool) -> String? {
        when(companyOpen, off: "the company page did not open", why, body)
    }

    func inApp(_ why: String, _ body: () -> Bool) -> String? {
        when(appOpen, off: "its app did not open", why, body)
    }

    func companyTab(_ name: String, _ tab: String) {
        screen(name) {
            inCompany("no company-tab-\(tab) button") {
                if !buttonUp(prefix: "company-tab-", wait: 0) { _ = tapBack() }
                return tapInStrip("company-tab-" + tab, stripPrefix: "company-tab-")
            }
        }
    }

    func openApp(_ title: String) -> String? {
        guard openPhoneApp(title) else {
            if lastOpenWhy == "hidden" { return "no \(title) tile on the Phone grid in this game (hidden or locked by progress)" }
            return "could not open phone-app-\(title) (\(lastOpenWhy))"
        }
        pause(1)
        clearPopups()
        if lastOpenWhy != "pick" && gridUp() { return "the \(title) tile did not open the app (locked in this game)" }
        return nil
    }

    func phoneApp(_ title: String, _ name: String) {
        screen(name) {
            let why: String? = openApp(title)
            appOpen = why == nil
            return why
        }
    }

    func appPart(_ name: String, _ id: String, strip: String) {
        screen(name) { inApp("no \(id) button") { tapInStrip(id, stripPrefix: strip) } }
    }

    func testA_FirstLaunch() {
        letter = "A"
        keepCoach = true
        if !Self.firstRunAllowed {
            stopped = "the first-run walk is off: it needs SCREENS_FIRST_RUN=1, set only where the game server is unreachable, because accepting the terms creates an online account"
        }
        screen("terms") { ok(has("terms-accept", wait: 25), "no terms screen: the terms were already accepted on this simulator") }
        act {
            let field: XCUIElement = app.textFields["terms-name"].firstMatch
            if field.waitForExistence(timeout: 2), ctap(field) {
                pause(0.8)
                field.typeText("Reviewer\n")
                pause(0.6)
            }
        }
        screen("terms-username") { ok(has("terms-accept"), "no terms screen") }
        act { _ = tapEnabled("terms-accept", wait: 2) }
        screen("start") { ok(has("start-new", wait: 15), "the start screen did not show") }
        act {
            if has("start-continue") { stopped = "a saved game is on this simulator and is not replaced, so the new-game walk is left out" }
        }
        screen("setup-0-face") {
            guard tapID("start-new") else { return "no start-new button" }
            return ok(has("avatar-continue", wait: 8), "no face step")
        }
        for part in ["hair", "outfit"] {
            screen("setup-0-face-" + part) { ok(tapID("avatar-part-" + part, wait: 2), "no avatar-part-\(part) segment") }
        }
        screen("setup-1-name") {
            guard tapEnabled("avatar-continue", wait: 3) else { return "Next stayed disabled on the face step" }
            return ok(has("founder-next-name", wait: 8), "the name step did not open")
        }
        screen("setup-2-country") {
            guard tapEnabled("founder-next-name", wait: 8) else { return "Next stayed disabled on the name step" }
            return ok(buttonUp(prefix: "country-", wait: 8), "the country step did not open")
        }
        screen("setup-3-trade") {
            guard tapID("country-GB", wait: 3) || tapPrefix("country-", wait: 2) else { return "no country row" }
            guard tapEnabled("founder-next-country", wait: 3) else { return "Next stayed disabled on the country step" }
            return ok(buttonUp(prefix: "trade-", wait: 40), "no trade rows loaded")
        }
        screen("setup-4-trade-detail") {
            let picked: Bool = has("trade-cafe") ? tapID("trade-cafe") : tapPrefix("trade-", wait: 2)
            guard picked else { return "no trade row" }
            return ok(has("trade-open", wait: 5), "the trade detail did not open")
        }
        screen("setup-5-company") {
            guard tapID("trade-open") else { return "no trade-open button" }
            return ok(has("setup-next", wait: 5), "the company step did not open")
        }
        act { _ = tapID("keyboard-done", wait: 1) }
        screen("setup-6-sign") {
            guard tapEnabled("setup-next") else { return "Next is not enabled on the company step" }
            return ok(has("setup-start", wait: 5), "the sign step did not open")
        }
        screen("first-home", settle: 3) {
            let start: XCUIElement = app.buttons["setup-start"]
            guard start.exists else { return "no setup-start button" }
            start.press(forDuration: 1.3)
            if has("founding-continue", wait: 14) { _ = tapID("founding-continue", wait: 2) }
            return ok(buttonUp(prefix: "tab-", wait: 30), "the game did not start")
        }
        act { clearPopups(8) }
        screen("home-one-company") { ok(homeVisible(8), "Home did not show") }
        screen("tutorial-company") {
            companyOpen = openCompanyRow(0)
            return ok(companyOpen, "the first company did not open from Home")
        }
        screen("tutorial-first-product") {
            // A feature tour (with a Next button) over the company page is stepped through; the tutorial's own marks stay.
            if has("coach-skip", wait: 1.5) { _ = tapID("coach-skip", wait: 0.5); pause(0.5) }
            return inCompany("no first-product picker on Sales") {
                tapInStrip("company-tab-sales", stripPrefix: "company-tab-") && has("first-item-confirm", wait: 5)
            }
        }
        screen("tutorial-price") {
            guard companyOpen else { return "the company page did not open" }
            let row: (Hit) -> Bool = { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix("first-item-") && h.id != "first-item-confirm" }
            guard tapWhere(wait: 2, row) else { return "no product row to pick" }
            guard seekEnabled("first-item-confirm") else { return "no enabled Start with this product button" }
            return ok(has("item-price-done", wait: 6), "the price sheet did not open after the first product")
        }
        act {
            _ = pressButton("item-price-done", wait: 1)
            pause(0.8)
            clearPopups()
        }
        screen("tutorial-next-day") {
            guard goTab("Home") else { return "no Home tab" }
            return ok(has("next-day", wait: 6), "Next day is not on Home")
        }
        screen("first-day-report", settle: 2.5) {
            guard tapID("next-day") else { return "no next-day button" }
            return ok(popupUp(20), "no report popup after the first day")
        }
        act { clearPopups(8) }
        screen("home-after-first-day") {
            guard goTab("Home") else { return "no Home tab" }
            return ok(homeVisible(6), "Home did not show after the first day")
        }
        // The first visit to the Phone tab shows its coach tour over the grid: that overlay is the step shown here.
        screen("tutorial-phone", settle: 1.5) {
            clearPopups()
            guard goTab("Phone") else { return "no Phone tab" }
            let coach: Bool = find(wait: 6, { (h: Hit) -> Bool in Self.coachIDs.contains(h.id) || h.id.hasPrefix("phone-app-") }) != nil
            if !coach { remark("tutorial-phone", "on screen: " + hits().filter { (h: Hit) -> Bool in h.type == .button }.prefix(30).map { (h: Hit) -> String in h.id + "|" + h.label.prefix(18) }.joined(separator: ", ")) }
            return ok(coach, "neither the Phone grid nor its tour showed")
        }
        screen("tutorial-inbox") {
            skipCoach()
            clearPopups()
            guard openPhoneApp("Inbox") else { return "could not open the Inbox from the Phone grid (\(lastOpenWhy))" }
            pause(1)
            return ok(!gridUp(), "the Inbox did not open")
        }
        act {
            keepCoach = false
            clearPopups()
            skipCoach()
        }
        screen("fresh-home") {
            guard goTab("Home") else { return "no Home tab" }
            return ok(homeVisible(6), "Home did not show")
        }
        screen("fresh-company-overview") {
            companyOpen = openCompanyRow(0)
            return ok(companyOpen, "the company did not open from Home")
        }
        companyTab("fresh-company-team", "team")
        companyTab("fresh-company-manage", "manage")
        companyTab("fresh-company-sales", "sales")
        companyTab("fresh-company-stats", "stats")
        screen("fresh-tab-startups") { ok(openTab("Startups"), "no Startups tab") }
        act { clearPopups() }
        screen("fresh-tab-group") { ok(goTab("Group"), "no Group tab") }
        screen("fresh-tab-store") { ok(goTab("Store"), "no Store tab") }
        screen("fresh-phone-grid") {
            guard goTab("Phone") else { return "no Phone tab" }
            var n = 0
            while !gridUp(2) && n < 3 {
                n += 1
                skipCoach()
                clearPopups()
                if !tapBack() { _ = goTab("Home"); _ = goTab("Phone") }
            }
            if !gridUp(2) { remark("phone-grid", "on screen: " + hits().filter { (h: Hit) -> Bool in h.type == .button }.prefix(30).map { (h: Hit) -> String in h.id + "|" + h.label.prefix(18) }.joined(separator: ", ")) }
            return ok(gridUp(6), "the Phone grid did not show")
        }
    }

    func testB_HomeAndTabs() {
        letter = "B"
        screen("home-two-companies") {
            guard goTab("Home") else { return "no Home tab" }
            return ok(homeVisible(6), "Home did not show")
        }
        page("home-goals") { ok(tapLabel("Rewards ready", wait: 2) || tapID("home-goal", wait: 1), "no goal strip on Home") }
        page("home-new-company") {
            toRoot()
            _ = goTab("Home")
            toRoot()
            let home: Bool = tapMid("home-new-company", drags: 8) || tapID("home-new-company", wait: 1) || tapLabel("Start a company", wait: 1)
            // The same page opens from the Group tab's add menu.
            let viaGroup: Bool = !home && goGroup("Overview") && tapID("group-add", wait: 2) && tapText("New company", wait: 3)
            if !home && !viaGroup {
                remark("new-company", "on screen: " + hits().filter { (h: Hit) -> Bool in h.type == .button }.prefix(30).map { (h: Hit) -> String in h.id + "|" + h.label.prefix(18) }.joined(separator: ", "))
                return "no Start a company button on Home or in the Group add menu"
            }
            return ok(has("back-button", wait: 4), "the new company page did not open")
        }
        var startups = false
        screen("tab-startups") {
            guard openTab("Startups") else { return "no Startups tab" }
            startups = !popupUp(1.2)
            return nil
        }
        act { clearPopups() }
        for part in ["Browse", "Your shares"] {
            screen("startups-" + part.lowercased().replacingOccurrences(of: " ", with: "-")) { when(startups, off: "Startups is locked in this game", "no \(part) part") { tapLabel(part, wait: 2) } }
        }
        screen("tab-group") { ok(goTab("Group"), "no Group tab") }
        for part in ["Overview", "People", "Suppliers"] {
            screen("group-" + part.lowercased()) { ok(goGroup(part), "no group-home-tab-\(part)") }
        }
        var entity = false
        screen("group-company") {
            guard goGroup("Overview"), tapPrefix("group-entity-", wait: 4) else { return "no company in the Group structure" }
            entity = has("group-back", wait: 4)
            return ok(entity, "the group company page did not open")
        }
        for part in ["Overview", "Management", "Boardroom", "Money"] {
            screen("group-company-" + part.lowercased()) {
                when(entity, off: "the group company page did not open", "no group-tab-\(part)") { tapInStrip("group-tab-" + part, stripPrefix: "group-tab-") }
            }
        }
        popup("group-add-menu") {
            guard goGroup("Overview") else { return "no Group overview" }
            return ok(tapID("group-add", wait: 2), "no group-add button")
        }
        screen("tab-store") { ok(goTab("Store"), "no Store tab") }
        screen("tab-phone") {
            guard goTab("Phone") else { return "no Phone tab" }
            return ok(gridUp(6), "the Phone grid did not show")
        }
    }

    func testC_Company() {
        letter = "C"
        screen("company-overview") {
            companyOpen = openCompanyRow(0)
            return ok(companyOpen, "no company row on Home")
        }
        lower("company-overview-lower", on: companyOpen, why: "the company page did not open")
        companyTab("company-team", "team")
        lower("company-team-lower", on: companyOpen, why: "the company page did not open")
        page("company-hire") { inCompany("no team-hire-workers button") { seekID("team-hire-workers") && has("back-button", wait: 4) } }
        popup("company-perks") { inCompany("no team-perks row") { seekID("team-perks") } }
        page("company-worker") { inCompany("no worker row in the roster") { seekPrefix("team-worker-") } }
        companyTab("company-manage", "manage")
        lower("company-manage-lower", on: companyOpen, why: "the company page did not open")
        popup("company-stock") { inCompany("no manage-stock row") { seekID("manage-stock") } }
        page("company-suppliers") { inCompany("no manage-suppliers row") { seekID("manage-suppliers") && has("back-button", wait: 4) } }
        page("company-equipment") { inCompany("no manage-equipment row for this trade") { seekID("manage-equipment") && has("back-button", wait: 4) } }
        page("company-licences") { inCompany("no manage-licences row for this trade") { seekID("manage-licences") && has("back-button", wait: 4) } }
        companyTab("company-sales", "sales")
        lower("company-sales-lower", on: companyOpen, why: "the company page did not open")
        popup("company-sales-item") { inCompany("no sales-item row") { seekPrefix("sales-item-") } }
        popup("company-marketing") { inCompany("no Marketing row") { seekLabelPrefix("Marketing") } }
        companyTab("company-stats", "stats")
        lower("company-stats-lower", on: companyOpen, why: "the company page did not open")
        screen("company-stats-customers") { inCompany("no stats-part-customers segment") { seekID("stats-part-customers") } }
        popup("company-invite") {
            inCompany("no jv-invite button on the overview of this company") {
                tapInStrip("company-tab-overview", stripPrefix: "company-tab-") && seekID("jv-invite")
            }
        }
        var look = false
        screen("company-customise") {
            guard companyOpen else { return "the company page did not open" }
            look = seekID("company-customise") && buttonUp(prefix: "company-look-", wait: 4)
            return ok(look, "no company-customise button, or its page did not open")
        }
        for part in ["name", "logo", "banner"] {
            screen("company-customise-" + part) {
                when(look, off: "the company customise page did not open", "no company-look-\(part) segment") { tapInStrip("company-look-" + part, stripPrefix: "company-look-") }
            }
        }
        act { if look { _ = tapBack() } }
        screen("second-company-overview") {
            companyOpen = openCompanyRow(1)
            return ok(companyOpen, "no second company row on Home")
        }
        companyTab("second-company-manage", "manage")
        companyTab("second-company-sales", "sales")
    }
}

extension ScreenShotsTests {
    func testP_FirstImpression() {
        letter = "P"
        shotNumber = 59
        func route(_ name: String) -> Bool {
            app.open(URL(string: "ledger://test/open?route=" + name)!)
            return true
        }
        screen("tutorial-light") { ok(route("tutorial") && (buttonUp(prefix: "company-card-", wait: 6) || has("coach-skip", wait: 6)), "the tutorial light did not show") }
        screen("paywall") { ok(route("paywall") && popupUp(6), "the paywall did not open") }
        act { clearPopups() }
        screen("founder-card") {
            guard route("gallery:first"), has("gallery-first-founder", wait: 8) else { return "no founder card entry in the gallery" }
            return ok(tapID("gallery-first-founder", wait: 2), "the founder card page did not open")
        }
        screen("title") { ok(route("title") && has("start-new", wait: 10), "the title screen did not show") }
    }
}
