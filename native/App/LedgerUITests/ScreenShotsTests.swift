import XCTest

final class ScreenShotsTests: FeatureTourCase {
    static let seenFlags: [String] = ["firstRun.tour.hint.phone", "firstRun.tour.hint.store", "firstRun.tour.hint.newCompany", "firstRun.tour.hint.ventures",
                                      "firstRun.tour.hint.bank", "firstRun.tour.hint.profile", "firstRun.tour.hint.rankings",
                                      "firstRun.tour.hint.insurance", "firstRun.tour.hint.auctions", "firstRun.tour.hint.marketplace", 
                                      "firstRun.tour.hint.invest", "firstRun.tour.hint.luxury",
                                      "firstRun.appHelp.bank", "firstRun.appHelp.market", "firstRun.appHelp.atlas", "firstRun.appHelp.inbox",
                                      "firstRun.appHelp.rankings", "firstRun.appHelp.airStay", "firstRun.appHelp.luxury",
                                      "firstRun.appHelp.marketplace"]
    static let coachIDs: [String] = ["coach-skip", "coach-next"]
    static let closeFirst: [String] = ["report-continue", "daily-continue", "review-later", "purchase-notice-dismiss"]

    static var showcaseArguments: [String] {
        var out: [String] = []
        for key in seenFlags {
            out.append("-" + key)
            out.append("YES")
        }
        return out + ["-showcase", "-showcase-rich", "-showcase-board", "-showcase-gold"] + SeededGame.flags + ["-ui-calm"]
    }

    static func extraArguments(for letter: String) -> [String] {
        switch letter {
        case "I": return ["-ui-signed-in", "-mock-admin"]
        case "J": return ["-showcase-empire"]
        case "C2": return ["-ui-tour-world", "-ui-tour-cafe-manager", "-ui-tour-company", "-ui-no-prompts"]
        case "C3": return ["-showcase-new", "-showcase-unlock-all"]
        case "K": return ["-showcase-gameover"]
        case "M2": return ["-showcase-level", "2"]
        case "N": return ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        case "P2": return ["-ui-menu", "-ui-away"]
        case "P3": return ["-ui-menu", "-showcase-no-game"]
        case "R", "R2": return ["-ui-signed-in", "-ui-tour-world", "-ui-no-prompts", "-ui-tour-build", "-ui-tour-build-funds"]
        case "X": return ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        case "Y": return ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        case "Z1", "Z2": return ["-showcase-new", "-showcase-unlock-all"]
        default: return []
        }
    }

    static let menuButtons: [String: String] = ["P2": "start-continue", "P3": "start-new"]

    static var firstRunAllowed: Bool { ProcessInfo.processInfo.environment["SCREENS_FIRST_RUN"] == "1" }

    var letter: String = "X"
    var shotNumber: Int = 0
    var stopped: String?
    var keepCoach: Bool = false
    var appOpen: Bool = false
    var companyOpen: Bool = false
    var testKey: String = "X"
    var relaunched: Bool = false
    var wideLines: [String] = []

    override func tearDown() {
        if !wideLines.isEmpty {
            let lines: String = wideLines.joined(separator: "\n")
            let a: XCTAttachment = XCTAttachment(string: lines)
            a.name = "WIDE-" + testKey
            a.lifetime = .keepAlways
            add(a)
            XCTFail("\(wideLines.count) texts or buttons reach past the side of the screen:\n" + lines)
            wideLines = []
        }
        super.tearDown()
    }

    func wideElements(_ label: String) -> [String] {
        treeCache = nil
        let tree: TreeNode = readTree()
        let w: CGRect = windowRect(tree)
        var out: [String] = []
        func visit(_ n: TreeNode) {
            let f: CGRect = n.frame
            if n.type == .scrollView || n.type == .collectionView {
                let spills: Bool = n.children.contains { (c: TreeNode) -> Bool in c.frame.maxX > f.maxX + 2 || c.frame.minX < f.minX - 2 }
                if spills && f.height < w.height * 0.5 { return }
            }
            if n.id.hasPrefix("skin-side-") { return }
            if (n.type == .staticText || n.type == .button), !f.isNull, !f.isInfinite, f.width >= 1, f.height >= 1, f.intersects(w),
               f.minX < w.minX - 1 || f.maxX > w.maxX + 1 {
                let name: String = n.id.isEmpty ? String(n.label.prefix(40)) : n.id
                out.append("\(label): \(name) runs from \(Int(f.minX)) to \(Int(f.maxX)) on a screen \(Int(w.width)) wide")
            }
            for c in n.children { visit(c) }
        }
        visit(tree)
        return out
    }

    override func setUp() {
        continueAfterFailure = true
        winCache = .zero
        smallTargets = [:]
        tappedTargets = []
        app = XCUIApplication()
        let fresh: Bool = name.contains("FirstLaunch")
        let test: String = name.components(separatedBy: " test").last.map { (t: String) -> String in String(t.prefix(while: { $0 != "_" })) } ?? "X"
        testKey = test
        relaunched = false
        testDeadline = Date().addingTimeInterval(13 * 60)
        if fresh && !Self.firstRunAllowed { return }
        app.launchArguments = fresh ? ["-showcase", "-ui-first-launch", "-ui-calm", "-ui-no-tracking"] : Self.showcaseArguments + Self.extraArguments(for: test)
        let began: Date = Date()
        let up: Bool = firstLaunch(fresh: fresh)
        if !up {
            relaunched = true
            app.terminate()
            app.launch()
        }
        let launched: Int = Int(Date().timeIntervalSince(began))
        if !fresh {
            let shown: Bool = reachStart(Self.launchWait)
            let took: Int = Int(Date().timeIntervalSince(began))
            let result: String = shown ? "shown" : "not shown"
            remark("launch-" + test, "launch call \(launched) s, first screen \(result) after \(took) s")
            if !shown && !revive() {
                stopped = "the first screen did not show within \(Int(Self.launchWait)) s of launch"
                keep(test + "00-launch-stuck")
                remark("stuck-" + test, launchDiag())
            }
        }
        testDeadline = Date().addingTimeInterval(13 * 60)
    }

    private func firstLaunch(fresh: Bool) -> Bool {
        let options = XCTExpectedFailure.Options()
        options.isStrict = false
        XCTExpectFailure("the first launch can fail on a cold simulator; it is tried once more", options: options) {
            app.launch()
        }
        return app.state == .runningForeground
    }

    private func reachStart(_ limit: TimeInterval) -> Bool {
        if testKey == "A" { return true }
        if testKey == "K" { return has("game-over-start", wait: limit) }
        if let button = Self.menuButtons[testKey] { return has(button, wait: limit) }
        return reachHome(limit)
    }

    func revive() -> Bool {
        guard !relaunched, app.state != .runningForeground else { return false }
        relaunched = true
        remark("relaunch-" + testKey, "the app was not running; it was launched once more")
        app.launch()
        winCache = .zero
        treeCache = nil
        appOpen = false
        companyOpen = false
        return reachStart(Self.launchWait)
    }

    static let launchWait: TimeInterval = 420

    func remark(_ label: String, _ text: String) {
        let a: XCTAttachment = XCTAttachment(string: text)
        a.name = "NOTE-" + label
        a.lifetime = .keepAlways
        add(a)
    }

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
            if app.state == .notRunning { return false }
            if let later = hit("alarm-choice-0") { tapCenter(later); pause(1) } else if popupUp() { closePopup() }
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
        wideLines += wideElements(label)
    }

    func skipped(_ label: String, _ why: String) {
        let a: XCTAttachment = XCTAttachment(string: "SKIPPED " + label + ": " + why)
        a.name = "SKIPPED-" + label
        a.lifetime = .keepAlways
        add(a)
        let seen: XCTAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        seen.name = "INSTEAD-" + label
        seen.lifetime = .keepAlways
        add(seen)
    }

    func ok(_ done: Bool, _ why: String) -> String? {
        if done { return nil }
        return why
    }

    @discardableResult
    func screen(_ name: String, settle: Double = 1.2, _ reach: () -> String?) -> Bool {
        shotNumber += 1
        let label: String = tag(name)
        if let why = stopped { skipped(label, why); return false }
        if Date() > testDeadline { skipped(label, "the time cap for this test was reached"); return false }
        _ = revive()
        if !keepCoach { skipCoach() }
        var why: String? = reach()
        if revive() { why = reach() }
        if let why { skipped(label, why); return false }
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
        if let b = find({ Self.coachIDs.contains($0.id) && $0.type == .button }), tapCenter(b) { pause(0.5) }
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

    func tapMid(_ id: String, drags: Int = 14) -> Bool {
        var n = 0
        var last: CGFloat = -1
        while n < drags + 6 {
            n += 1
            guard let h = find(wait: n == 1 ? 2 : 0.4, { (x: Hit) -> Bool in x.id == id }) else { dragPage(-360); continue }
            let w: CGRect = win()
            let off: CGFloat = h.frame.midY - w.midY
            let stuck: Bool = abs(h.frame.midY - last) < 2
            if abs(off) < 160 || (stuck && h.frame.midY > w.minY + 60 && h.frame.midY < w.maxY - 90) { return touch(h) }
            last = h.frame.midY
            dragPage(off > 0 ? -min(420, off) : min(420, -off))
        }
        return false
    }

    func storeTop() -> Bool { goTab("Home") && goTab("Store") }
    func seekPrefix(_ prefix: String) -> Bool { seek { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix(prefix) } }
    func seekEnabled(_ id: String) -> Bool { seek { (h: Hit) -> Bool in h.type == .button && h.enabled && h.id == id } }
    func seekLabel(_ label: String) -> Bool { seek { (h: Hit) -> Bool in h.type == .button && h.label == label } }
    func seekLabelPrefix(_ prefix: String) -> Bool { seek { (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix(prefix) } }
    func seekText(_ text: String) -> Bool {
        seek { (h: Hit) -> Bool in (h.type == .button || h.type == .cell) && h.label.localizedCaseInsensitiveContains(text) }
    }

    func pressButton(_ id: String, wait: TimeInterval = 2) -> Bool {
        guard let b = find(wait: wait, { $0.id == id && $0.type == .button }) else { return false }
        return tapCenter(b)
    }

    func buttonUp(prefix: String, wait: TimeInterval) -> Bool {
        let found: Hit? = find(wait: wait, { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix(prefix) })
        return found != nil
    }

    func tapInStrip(_ id: String, stripPrefix: String) -> Bool {
        openManageFor(id)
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

    func openCompanyRow(_ n: Int) -> Bool {
        clearPopups()
        if !goTab("Home") { _ = tapBack(); _ = goTab("Home") }
        if find(wait: 3, { (h: Hit) -> Bool in h.id.hasPrefix("home-company-") }) == nil { clearPopups(); _ = goTab("Home") }
        guard bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("home-company-") }, wait: 6, search: true) != nil else {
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
        for _ in 0..<3 {
            if !keepCoach { skipCoach() }
            if has("company-tab-dashboard", wait: 3) || has("back-button") { return true }
            if keepCoach && find({ (h: Hit) -> Bool in Self.coachIDs.contains(h.id) }) != nil { return true }
        }
        remark("company-open-\(n)", "after the tap: " + hits().filter { (h: Hit) -> Bool in h.type == .button }.prefix(30).map { (h: Hit) -> String in h.id + "|" + h.label.prefix(18) }.joined(separator: ", "))
        return false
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

    func companyRoot() -> Bool {
        for step in 0..<3 {
            var pulls = 0
            while !buttonUp(prefix: "company-tab-manage", wait: 0.4) && pulls < 4 { dragPage(420); pulls += 1 }
            if buttonUp(prefix: "company-tab-manage", wait: 0) { return true }
            if step < 2 { _ = tapBack(); pause(0.4) }
        }
        return false
    }

    func openTile(_ id: String) -> Bool {
        companyRoot() && tapInStrip("company-tab-manage", stripPrefix: "company-tab-") && seekID(id)
    }

    func openFirstPrice() -> Bool { openTile("company-tab-sales") && seekPrefix("sales-item-") }

    func companyTab(_ name: String, _ tab: String) {
        screen(name) {
            inCompany("no company-tab-\(tab) button") {
                var pulls = 0
                while !buttonUp(prefix: "company-tab-", wait: 0.4) && pulls < 4 { dragPage(420); pulls += 1 }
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

    func phoneApp(_ title: String, _ name: String, tab: String? = nil) {
        screen(name) {
            let why: String? = openApp(title)
            appOpen = why == nil
            if why == nil, let tab, !tapID("phone-tab-" + tab, wait: 3) { return "no phone-tab-\(tab) button" }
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
        screen("start") { ok(has("start-new", wait: 40), "the start menu did not show") }
        act {
            if has("start-continue") { stopped = "a saved game is on this simulator and is not replaced, so the new-game walk is left out" }
        }
        screen("terms") {
            guard tapID("start-new") else { return "no start-new button" }
            return ok(has("terms-accept", wait: 15), "no terms screen after Start")
        }
        act {
            if let field = find(wait: 2, { $0.id == "terms-name" && $0.type == .textField }), tapCenter(field) {
                pause(0.8)
                app.typeText("Reviewer\n")
                pause(0.6)
            }
        }
        screen("setup-0-face") {
            guard tapEnabled("terms-accept", wait: 4) else { return "the terms could not be accepted" }
            return ok(has("avatar-continue", wait: 25), "no face step")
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
        screen("setup-3-home-empty") {
            guard tapShownCountry() else { return "no country row above the Start button" }
            guard tapEnabled("founder-start", wait: 3) else { return "Start stayed disabled on the country step" }
            return ok(has("home-start-business", wait: 40), "Home did not show the start-a-business card")
        }
        screen("founding-1-trade") {
            guard tapID("home-start-business") else { return "no start-a-business button" }
            return ok(buttonUp(prefix: "trade-", wait: 40), "no trade rows loaded")
        }
        screen("founding-2-trade-chosen") {
            let picked: Bool = has("trade-cafe") ? tapID("trade-cafe") : tapPrefix("trade-", wait: 2)
            guard picked else { return "no trade row" }
            guard tapID("first-trade-open", search: true) else { return "no button to open the chosen trade" }
            return ok(has("new-company-start", wait: 5), "the name page did not show")
        }
        screen("founding-3-setup") {
            return ok(has("new-company-start", wait: 6), "the name page did not open")
        }
        act { _ = tapID("keyboard-done", wait: 1) }
        screen("founding-4-sign") {
            guard tapEnabled("new-company-start") else { return "the papers cannot be written" }
            app.signFounding()
            return ok(has("new-company-pay", wait: 5), "the sign step did not open")
        }
        screen("founding-5-registered", settle: 3) {
            guard tapEnabled("new-company-pay") else { return "Pay and register is not enabled" }
            return ok(has("new-company-set-up", wait: 14), "the registered page did not open")
        }
        screen("founding-6-set-up", settle: 3) {
            guard tapID("new-company-set-up", wait: 4) else { return "no button to set the company up" }
            return ok(has("setup-open", wait: 14), "the set-up list did not open")
        }
        let arrived: Bool = screen("first-home", settle: 3) {
            guard tapID("tab-Home", wait: 4) else { return "no Home tab" }
            return ok(buttonUp(prefix: "tab-", wait: 30), "the game did not start")
        }
        XCTAssertTrue(arrived || stopped != nil, "a new player did not reach their first Home")
        act { clearPopups(8) }
        screen("home-one-company") { ok(homeVisible(8), "Home did not show") }
        screen("tutorial-company") {
            companyOpen = openCompanyRow(0)
            return ok(companyOpen, "the first company did not open from Home")
        }
        screen("tutorial-price") {
            inCompany("no product row on Sales") {
                tapInStrip("company-tab-sales", stripPrefix: "company-tab-") && tapPrefix("sales-item-", wait: 4) && has("item-price-parts", wait: 5)
            }
        }
        act {
            if !pressButton("item-price-done", wait: 1) { _ = tapBack() }
            pause(0.8)
        }
        screen("tutorial-hire") {
            inCompany("no Hire button on Team") { tapInStrip("company-tab-team", stripPrefix: "company-tab-") && has("team-hire-workers", wait: 4) }
        }
        act {
            if tapID("team-hire-workers") { pause(1); _ = tapBack() }
        }
        screen("tutorial-equipment") {
            inCompany("no Equipment card on Manage") { tapInStrip("company-tab-manage", stripPrefix: "company-tab-") && has("manage-equipment", wait: 4) }
        }
        act {
            if tapID("manage-equipment") { pause(1); _ = tapBack() }
        }
        screen("tutorial-suppliers") {
            inCompany("no Suppliers card on Manage") { tapInStrip("company-tab-manage", stripPrefix: "company-tab-") && has("manage-suppliers", wait: 4) }
        }
        act {
            if tapID("manage-suppliers") { pause(1); _ = tapID("coach-next", wait: 2); _ = tapBack() }
        }
        screen("tutorial-next-day") {
            guard goTab("Home") else { return "no Home tab" }
            return ok(has("next-day", wait: 6), "Next day is not on Home")
        }
        screen("first-day-report", settle: 2.5) {
            guard tapID("next-day") else { return "no next-day button" }
            return ok(popupUp(20), "no report after the first day")
        }
        act {
            clearPopups(8)
            keepCoach = false
            _ = tapID("coach-next", wait: 1)
            clearPopups()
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
        companyTab("fresh-company-results", "results")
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
        var lower = 0
        for step in 1...4 {
            let shown: Bool = screen("home-down-" + String(step)) {
                guard goTab("Home") else { return "no Home tab" }
                dragPage(-420)
                return ok(!has("home-arrange", wait: 1), "Home still offers Arrange")
            }
            if shown { lower += 1 }
        }
        act { for _ in 0..<lower { dragPage(420) } }
        page("home-goals") { ok(tapID("home-goals", wait: 2), "no goal strip on Home") }
        page("home-new-company") {
            toRoot()
            _ = goTab("Home")
            toRoot()
            let home: Bool = tapMid("home-new-company", drags: 8) || tapID("home-new-company", wait: 1) || tapLabel("Start a company", wait: 1)
            let viaGroup: Bool = !home && goGroup("Overview") && tapID("group-add", wait: 2) && tapText("New company", wait: 3)
            if !home && !viaGroup {
                remark("new-company", "on screen: " + hits().filter { (h: Hit) -> Bool in h.type == .button }.prefix(30).map { (h: Hit) -> String in h.id + "|" + h.label.prefix(18) }.joined(separator: ", "))
                return "no Start a company button on Home or in the Group add menu"
            }
            return ok(has("back-button", wait: 4), "the new company page did not open")
        }
        screen("tab-group") { ok(goTab("Group"), "no Group tab") }
        for part in ["Overview", "People"] {
            screen("group-" + part.lowercased()) { ok(goGroup(part), "no group-home-tab-\(part)") }
        }
        var entity = false
        screen("group-company") {
            guard goGroup("Overview"), tapPrefix("group-entity-", wait: 4) else { return "no company in the Group structure" }
            entity = has("back-button", wait: 4)
            return ok(entity, "the group company page did not open")
        }
        for part in ["Overview", "Management", "Boardroom", "Owners"] {
            screen("group-company-" + part.lowercased()) {
                when(entity, off: "the group company page did not open", "no group-tab-\(part)") { tapInStrip("group-tab-" + part, stripPrefix: "group-tab-") }
            }
        }
        page("group-add-menu") {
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
        page("company-perks") { inCompany("no team-perks row") { seekID("team-perks") } }
        companyTab("company-manage", "manage")
        lower("company-manage-lower", on: companyOpen, why: "the company page did not open")
        page("company-equipment") { inCompany("no manage-equipment row for this trade") { seekID("manage-equipment") && has("back-button", wait: 4) } }
        page("company-licences") { inCompany("no manage-licences row for this trade") { seekID("manage-licences") && has("back-button", wait: 4) } }
        companyTab("company-sales", "sales")
        lower("company-sales-lower", on: companyOpen, why: "the company page did not open")
        page("company-sales-item") { inCompany("no sales-item row") { openFirstPrice() } }
        page("company-marketing") { inCompany("no Marketing row") { openTile("manage-marketing") } }
        companyTab("company-results", "results")
        lower("company-results-lower", on: companyOpen, why: "the company page did not open")
        screen("company-partners") {
            inCompany("no partners card on the overview of this company") {
                tapInStrip("company-tab-dashboard", stripPrefix: "company-tab-") && bringIn({ (h: Hit) -> Bool in h.id == "empty-partners" }, wait: 4, search: true) != nil
            }
        }
        var look = false
        screen("company-customise") {
            guard companyOpen else { return "the company page did not open" }
            look = companyRoot() && seekID("company-customise") && buttonUp(prefix: "company-look-", wait: 4)
            return ok(look, "no company-customise button, or its page did not open")
        }
        for (part, shows) in [("logo", "company-all-logos"), ("banner", "company-all-banners"), ("name", "company-rename")] {
            screen("company-customise-" + part) {
                guard look else { return "the company customise page did not open" }
                guard seekID("company-look-" + part) else { return "no \(part) tab" }
                return ok(bringIn({ (h: Hit) -> Bool in h.id == shows }, wait: 4, search: true) != nil, "the \(part) tab did not show its part")
            }
        }
        act { if look { _ = tapBack() } }
        screen("second-company-overview") {
            companyOpen = openCompanyRow(1)
            return ok(companyOpen, "no second company row on Home")
        }
        companyTab("second-company-team", "team")
        page("company-worker") {
            inCompany("no worker row in the roster") { seek(drags: 10) { (h: Hit) -> Bool in h.type == .button && (h.id.hasPrefix("team-worker-") || h.id.hasPrefix("team-group-")) } }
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
        screen("plans") { ok(route("plans") && has("store-pass-row", wait: 6), "Plans and pass did not open") }
        act { clearPopups() }
        screen("founder-card") {
            guard route("gallery:first"), has("gallery-first-founder", wait: 8) else { return "no founder card entry in the gallery" }
            return ok(tapID("gallery-first-founder", wait: 2), "the founder card page did not open")
        }
    }

    func testP2_StartMenuSaved() {
        letter = "P"
        shotNumber = 62
        screen("start-menu-saved", settle: 4) { ok(has("start-continue", wait: 10), "the start menu did not show a game to continue") }
    }

    func testP3_StartMenuNew() {
        letter = "P"
        shotNumber = 63
        screen("start-menu-new", settle: 4) {
            guard !has("start-continue", wait: 3) else { return "this simulator has a saved game" }
            return ok(has("start-new", wait: 10), "the start menu did not show")
        }
    }
}

extension ScreenShotsTests {
    private func tapShownCountry() -> Bool {
        guard let start = find(wait: 3, { (h: Hit) -> Bool in h.id == "founder-start" }) else { return false }
        return tapWhere(wait: 3) { (h: Hit) -> Bool in
            h.type == .button && h.id.hasPrefix("country-") && h.frame.minY > 0 && h.frame.maxY < start.frame.minY - 24
        }
    }

    private func openBuild() -> Bool {
        clearPopups(4)
        guard goTab("Map") else { return false }
        toRoot()
        return has("build-overview-open", wait: 6) || has("build-buy-plot", wait: 2) || has("build-filter-All", wait: 2)
    }

    private func buildMap() -> Bool {
        guard openBuild() else { return false }
        if has("city-more-back", wait: 1) { _ = tapID("city-more-back") }
        if !has("build-buy-plot", wait: 1) { _ = tapID("build-overview-open", wait: 3) }
        return has("build-buy-plot", wait: 6)
    }

    private func buildList() -> Bool {
        guard buildMap() else { return false }
        return tapID("build-filter-Buildings", wait: 4, search: true)
    }

    private func buildRow(_ prefix: String) -> Bool {
        buildList() && tapWhere(wait: 4, search: true) { (h: Hit) -> Bool in h.id.hasPrefix(prefix) && h.type == .button }
    }

    private func landContract() -> Bool {
        guard buildMap(), tapID("build-buy-plot", wait: 4), has("plot-continue", wait: 8) else { return false }
        guard tapID("plot-continue", wait: 3, search: true), tapID("plot-read", wait: 6, search: true) else { return false }
        return has("contract-continue", wait: 8)
    }

    private func drawOnPad() -> Bool {
        guard let pad = bringIn({ (h: Hit) -> Bool in h.id == "signature-pad" }, wait: 4, search: true) else { return false }
        let origin: XCUICoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let from: XCUICoordinate = origin.withOffset(CGVector(dx: pad.frame.minX + pad.frame.width * 0.15, dy: pad.frame.midY - 20))
        let to: XCUICoordinate = origin.withOffset(CGVector(dx: pad.frame.minX + pad.frame.width * 0.85, dy: pad.frame.midY + 20))
        from.press(forDuration: 0.05, thenDragTo: to)
        pause(0.4)
        return true
    }

    func testR_Build() {
        letter = "R"
        screen("build-overview") { ok(buildMap(), "the Build overview did not open") }
        screen("build-list") { ok(buildList(), "the property list did not open") }
        screen("build-finished-building") { ok(buildRow("build-building-") && has("building-overview", wait: 6), "no finished building to open") }
        screen("build-rent-building") { ok(tapID("building-rent", wait: 3, search: true) && has("rent-slider", wait: 6), "the rent page did not open") }
        screen("build-extend") {
            ok(buildRow("build-building-") && tapID("building-bigger", wait: 3, search: true) && tapID("building-upgrade", wait: 3, search: true) && has("upgrade-continue", wait: 6), "the extend page did not open")
        }
        screen("build-rent-place") { ok(buildMap() && tapID("build-rent-place", wait: 3, search: true) && has("stay-explore", wait: 6), "the places to rent did not open") }
    }

    func testR2_BuildLand() {
        letter = "R"
        shotNumber = 6
        screen("build-buy-land") { ok(buildMap() && tapID("build-buy-plot", wait: 4) && has("plot-continue", wait: 8), "Buy land did not open") }
        screen("build-land-plot") { ok(tapID("plot-continue", wait: 3, search: true) && has("plot-read", wait: 6), "the plot for sale did not open") }
        screen("build-land-contract") { ok(tapID("plot-read", wait: 3, search: true) && has("contract-continue", wait: 8), "the contract did not open") }
        screen("build-signing") { ok(tapID("contract-continue", wait: 3, search: true) && has("contract-sign", wait: 6), "the signing sheet did not open") }
        screen("build-payments", settle: 3) {
            guard drawOnPad(), tapID("contract-sign", wait: 3, search: true) else { return "could not sign" }
            return ok(has("contract-status", wait: 10), "the contract page did not open after signing")
        }
        screen("build-own-plot") {
            guard landContract(), tapID("contract-pay-cash", wait: 4, search: true), tapID("contract-continue", wait: 3, search: true) else { return "could not buy a plot for cash" }
            return ok(has("plot-ways", wait: 8), "the plot page did not open")
        }
        screen("build-rent-plot") {
            ok(tapID("plot-rent", wait: 3, search: true) && has("plot-let-apply", wait: 6), "the plot letting page did not open")
        }
        screen("build-design") {
            ok(buildRow("build-plot-") && tapID("plot-build", wait: 4, search: true) && has("build-next", wait: 8), "the design page did not open")
        }
        screen("build-who-builds") { ok(tapThroughBuildSteps() && has("build-continue", wait: 6), "the builder choice did not open") }
        screen("build-site") { ok(tapID("build-continue", wait: 3, search: true) && has("project-status", wait: 8), "the site did not open") }
        screen("build-list-with-site") { ok(buildList(), "the property list did not open") }
    }
}

extension ScreenShotsTests {
    func testC2_Management() {
        letter = "C"
        shotNumber = 40
        screen("managed-overview") {
            companyOpen = openCompanyRow(0)
            return ok(companyOpen, "no company row on Home")
        }
        companyTab("managed-team", "team")
        page("managed-manager") { inCompany("no manager row") { seekID("manager-row") && has("manager-header", wait: 4) } }
        for (name, id) in [("managed-manager-talk", "manager-talk"), ("managed-manager-did", "manager-did"), ("managed-manager-free", "manager-free"), ("managed-manager-pay", "manager-pay-talk")] {
            screen(name) { inCompany("no \(id) row on the manager page") { seekID("manager-row") && seekID(id) } }
            act { backToCompany() }
        }
        page("managed-worker") {
            inCompany("no worker row in the roster") { seek(drags: 10) { (h: Hit) -> Bool in h.type == .button && (h.id.hasPrefix("team-worker-") || h.id.hasPrefix("team-group-")) } }
        }
        page("managed-hire") { inCompany("no team-hire-workers button") { seekID("team-hire-workers") && has("back-button", wait: 4) } }
        screen("managed-hire-applicant") { inCompany("no applicant after the agency") { seekID("team-hire-workers") && engageAgency() } }
        act { backToCompany() }
        companyTab("managed-manage", "manage")
        page("managed-suppliers") { inCompany("no manage-suppliers row") { seekID("manage-suppliers") && has("back-button", wait: 4) } }
        screen("managed-supplier-list") { inCompany("no good to choose") { seekID("manage-suppliers") && seekPrefix("suppliers-choose-") } }
        screen("managed-supplier") { inCompany("no supplier row") { seekPrefix("supplier-row-") } }
        act { backToCompany() }
        companyTab("managed-manage-again", "manage")
        page("managed-equipment") { inCompany("no manage-equipment row") { seekID("manage-equipment") && has("back-button", wait: 4) } }
        screen("managed-equipment-item") {
            inCompany("no machine to open") { seekID("manage-equipment") && seek { (h: Hit) -> Bool in h.type == .button && (h.id.hasPrefix("equipment-unit-") || h.id.hasPrefix("equipment-vehicle-")) } }
        }
        act { backToCompany() }
        companyTab("managed-sales", "sales")
        page("managed-campaign") { inCompany("no Marketing row") { openTile("manage-marketing") } }
        page("managed-price") { inCompany("no sales-item row") { openFirstPrice() } }
    }

    func testC3_ManagementEmpty() {
        letter = "C"
        shotNumber = 70
        screen("new-overview") {
            companyOpen = openCompanyRow(0)
            return ok(companyOpen, "no company row on Home")
        }
        companyTab("new-team", "team")
        page("new-hire") { inCompany("no team-hire-workers button") { seekID("team-hire-workers") && has("back-button", wait: 4) } }
        companyTab("new-sales", "sales")
        page("new-marketing") { inCompany("no Marketing row") { openTile("manage-marketing") } }
        screen("new-marketing-offers") { inCompany("no agency offers") { openTile("manage-marketing") && seekID("marketing-ask") && buttonUp(prefix: "marketing-offer-", wait: 4) } }
        act { backToCompany() }
        companyTab("new-manage", "manage")
        page("new-suppliers") { inCompany("no manage-suppliers row") { seekID("manage-suppliers") && has("back-button", wait: 4) } }
        page("new-equipment") { inCompany("no manage-equipment row") { seekID("manage-equipment") && has("back-button", wait: 4) } }
    }

    private func backToCompany() {
        var n = 0
        while n < 4 && !buttonUp(prefix: "company-tab-", wait: 0.4) && tapBack() { n += 1; pause(0.4) }
    }
}
