import XCTest

final class WayBackWalkTests: XCTestCase {
    private struct Page {
        var ids: Set<String>
        var titles: [String]
        var tab: String

        var label: String { "\(tab): " + titles.prefix(3).joined(separator: " / ") }

        func matches(_ other: Page) -> Bool {
            let union = ids.union(other.ids).count
            guard union > 0 else { return titles == other.titles }
            return tab == other.tab && Double(ids.intersection(other.ids).count) / Double(union) >= 0.6
        }
    }

    private var app: XCUIApplication!
    private var game = "rich"
    private var count = 0

    private var outDir: String { ProcessInfo.processInfo.environment["WALK_OUT"] ?? NSTemporaryDirectory() }

    override func setUp() { continueAfterFailure = true }

    private func write(_ line: String) {
        let path = outDir + "/walk.tsv"
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        guard let handle = FileHandle(forWritingAtPath: path) else { return }
        handle.seekToEndOfFile()
        handle.write(Data((line + "\n").utf8))
        try? handle.close()
    }

    private func shot(_ name: String) -> String {
        if count == 0 { count = ((try? FileManager.default.contentsOfDirectory(atPath: outDir))?.filter { $0.hasPrefix(game + "-") }.count ?? 0) }
        count += 1
        let file = "\(game)-\(String(format: "%03d", count))-\(name.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "-", options: .regularExpression)).png"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: outDir + "/" + file))
        return file
    }

    private func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    private var arguments: [String] {
        let base = ScreenShotsTests.showcaseArguments.filter { $0 != "-ui-calm" } + ["-ui-coach-off", "-ui-no-prompts"]
        return game == "rich" ? base : base.filter { !["-showcase-rich", "-showcase-board", "-showcase-gold"].contains($0) } + ["-showcase-new"]
    }

    private func launch() {
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        _ = app.buttons["next-day"].waitForExistence(timeout: 600)
        pause(2)
        clearCards()
        pause(1)
    }

    private func clearCards() {
        for _ in 0..<6 {
            var closed = false
            for id in ["confirm-go", "alarm-choice-0", "moment-continue", "home-decision-option-0", "report-continue", "Later"] {
                let button = app.buttons[id].firstMatch
                if button.exists && button.isHittable { button.tap(); closed = true; pause(1) }
            }
            if !closed { return }
        }
    }

    private func page() -> Page {
        var ids = Set<String>()
        var titles: [(CGFloat, String)] = []
        var tab = "-"
        let width = app.frame.width
        let height = app.frame.height
        func visit(_ node: XCUIElementSnapshot) {
            let frame = node.frame
            let visible = frame.width > 0 && frame.maxX > 1 && frame.minX < width - 1 && frame.maxY > 0 && frame.minY < height
            if visible {
                if !node.identifier.isEmpty && !node.identifier.hasPrefix("tab-") && !node.identifier.hasPrefix("toast") { ids.insert(node.identifier) }
                if node.identifier.hasPrefix("tab-") && node.isSelected { tab = String(node.identifier.dropFirst(4)) }
                if node.elementType == .staticText && frame.minY > 50 && frame.minY < 260 && !node.label.isEmpty { titles.append((frame.minY, node.label)) }
            }
            node.children.forEach(visit)
        }
        if let root = try? app.snapshot() { visit(root) }
        return Page(ids: ids, titles: titles.sorted { $0.0 < $1.0 }.map { $0.1 }, tab: tab)
    }

    private func element(_ step: String) -> XCUIElement {
        if step.hasPrefix("text:") { return app.buttons[String(step.dropFirst(5))].firstMatch }
        if step.hasSuffix("*") {
            return app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", String(step.dropLast()))).firstMatch
        }
        return app.buttons[step].firstMatch
    }

    @discardableResult
    private func press(_ step: String, wait: Double = 4) -> Bool {
        let target = element(step)
        guard target.waitForExistence(timeout: wait) else { return false }
        for _ in 0..<5 where !target.isHittable { app.swipeUp(velocity: .slow); pause(0.4) }
        for _ in 0..<5 where !target.isHittable { app.swipeDown(velocity: .slow); pause(0.4) }
        guard target.isHittable else { return false }
        target.tap()
        pause(1.8)
        return true
    }

    private var exits: [String] {
        ["back-button", "city-place-close", "city-card-close", "city-job-close", "person-close", "city-land-close", "city-party-close", "city-away-close", "build-overview-close", "popup-close", "confirm-cancel", "phone-home-button"]
    }

    private func visibleExit() -> XCUIElement? {
        for id in exits {
            let button = app.buttons[id].firstMatch
            if button.exists && button.isHittable { return button }
        }
        for label in ["Back", "Close", "Cancel", "Done"] {
            let button = app.buttons[label].firstMatch
            if button.exists && button.isHittable { return button }
        }
        return nil
    }

    private func edgeSwipe() {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.001, dy: 0.45))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.45)), withVelocity: .default, thenHoldForDuration: 0.1)
        pause(1.8)
    }

    private func reach(_ path: [String]) -> Bool {
        app?.terminate()
        launch()
        for step in path where !press(step, wait: 8) { return false }
        return true
    }

    private func done(_ door: String) -> Bool {
        let rows = (try? String(contentsOfFile: outDir + "/walk.tsv", encoding: .utf8)) ?? ""
        return rows.contains("\(game)\t\(door)\t")
    }

    private func check(_ door: String, _ path: [String]) {
        guard let last = path.last, !done(door) else { return }
        let lead = Array(path.dropLast())
        guard reach(lead) else { write("\(game)\t\(door)\tNOT REACHED\t\t\t\t"); return }
        let target = element(last)
        guard target.waitForExistence(timeout: 6) else { write("\(game)\t\(door)\tDOOR MISSING\t\t\t\t\(shot(door + "-missing"))"); return }
        for _ in 0..<5 where !target.isHittable { app.swipeUp(velocity: .slow); pause(0.4) }
        let before = page()
        let beforeShot = shot(door + "-before")
        let beforeY = (try? target.snapshot().frame.minY) ?? 0
        guard press(last) else { write("\(game)\t\(door)\tDOOR NOT HITTABLE\t\t\t\t\(beforeShot)"); return }
        let opened = page()
        let openShot = shot(door + "-open")
        if opened.matches(before) && opened.ids == before.ids { write("\(game)\t\(door)\tNOTHING OPENED\t\t\t\t\(openShot)"); return }
        var exitName = "none"
        var backResult = "stuck"
        if let exit = visibleExit() {
            exitName = exit.identifier.isEmpty ? exit.label : exit.identifier
            exit.tap()
            pause(1.8)
            backResult = verdict(before, opened, target, beforeY)
        } else if target.exists && target.isHittable {
            target.tap()
            pause(1.8)
            let again = verdict(before, opened, target, beforeY)
            if again.hasPrefix("one step back") { exitName = "same button again"; backResult = again }
        }
        let backShot = shot(door + "-back")
        var swipeResult = "not tried"
        if reach(path) {
            edgeSwipe()
            swipeResult = verdict(before, opened, element(last), beforeY)
        }
        let swipeShot = shot(door + "-swipe")
        write("\(game)\t\(door)\t\(exitName)\t\(backResult)\t\(swipeResult)\t\(before.label) => \(opened.label)\t\(beforeShot) \(openShot) \(backShot) \(swipeShot)")
    }

    private func verdict(_ before: Page, _ opened: Page, _ target: XCUIElement, _ beforeY: CGFloat) -> String {
        let now = page()
        if now.matches(before) {
            guard let frame = try? target.snapshot().frame else { return "one step back" }
            let moved = Int(frame.minY - beforeY)
            return abs(moved) > 40 ? "one step back, scroll moved \(moved)" : "one step back"
        }
        if now.matches(opened) { return "stayed" }
        return "WRONG: " + now.label
    }

    private func buttonIDs() -> [String] {
        var ids: [String] = []
        let width = app.frame.width
        let height = app.frame.height
        func visit(_ node: XCUIElementSnapshot) {
            let frame = node.frame
            if node.elementType == .button && !node.identifier.isEmpty && frame.midX > 0 && frame.midX < width && frame.midY > 50 && frame.midY < height - 110 { ids.append(node.identifier) }
            node.children.forEach(visit)
        }
        if let root = try? app.snapshot() { visit(root) }
        return ids
    }

    private func children(of path: [String], limit: Int, skipping: [String] = []) -> [String] {
        guard reach(path) else { return [] }
        let chrome = ["back-button", "next-day", "popup-close", "gold-pill", "home-bell", "toast", "app-tools", "coach"] + skipping
        var found: [String] = []
        var kinds: [String: Int] = [:]
        for _ in 0..<5 {
            for id in buttonIDs() {
                if id.hasPrefix("tab-") || chrome.contains(where: { id.hasPrefix($0) }) || found.contains(id) { continue }
                let button = app.buttons[id].firstMatch
                guard button.exists && button.isHittable else { continue }
                let kind = id.replacingOccurrences(of: "[-.|]?[0-9].*$", with: "", options: .regularExpression)
                kinds[kind, default: 0] += 1
                if kinds[kind, default: 0] <= 1 { found.append(id) }
            }
            if found.count >= limit { break }
            app.swipeUp(velocity: .slow)
            pause(0.5)
        }
        write("\(game)\tDOORS under \(path.joined(separator: " > "))\t\(found.joined(separator: " "))\t\t\t\t")
        return Array(found.prefix(limit))
    }

    private func walkMap() {
        let map = ["tab-Map"]
        let list = map + ["city-list"]
        let panel = map + ["build-overview-open"]
        launch()
        check("map list mode", list)
        check("list row free place", list + ["city-row-free*"])
        check("see the place", list + ["city-row-free*", "city-see"])
        check("own place", list + ["city-row-mine*"])
        for door in ["city-open-building", "city-open-company", "city-open-home", "city-open-property"] {
            if reach(list + ["city-row-mine*"]), element(door).exists { check("own place " + door, list + ["city-row-mine*", door]) }
        }
        check("city picker", map + ["build-city"])
        check("overview panel", panel)
        for door in ["build-city-rentals", "build-buy-plot", "build-rent-place", "city-records-open", "build-together", "build-my-home", "build-landmarks", "build-events"] {
            check(door, panel + [door])
        }
        for layer in ["customers", "prices", "noise", "free"] { check("layer " + layer, map + ["city-layer-" + layer]) }
        for (hub, limit) in [("city-records-open", 10), ("build-my-home", 8), ("build-buy-plot", 4), ("build-rent-place", 4), ("build-landmarks", 4)] {
            for child in children(of: panel + [hub], limit: limit) { check("\(hub) > \(child)", panel + [hub, child]) }
        }
    }

    private func walkCompany() {
        let company = ["home-company-*"]
        let manage = company + ["text:Manage"]
        check("company from Home", company)
        check("company Manage", manage)
        for child in children(of: manage, limit: 24, skipping: ["company-close", "home-company", "company-tab"]) {
            check("Manage > " + child, manage + [child])
        }
        if reach(manage) {
            for child in children(of: manage, limit: 3, skipping: ["company-close", "home-company"]) {
                guard reach(manage + [child]) else { continue }
                let open = page()
                let openShot = shot("nextday-from-" + child)
                if !press("next-day") { write("\(game)\tNext day on \(child)\tno Next day button here\t\t\t\(open.label)\t\(openShot)"); continue }
                pause(20)
                clearCards()
                pause(3)
                write("\(game)\tNext day on \(child)\tpressed\t\(page().label)\t\t\(open.label)\t\(openShot) \(shot("after-nextday-" + child))")
            }
        }
    }

    private func walkPhone() {
        let apps = ["Bank", "Insurance", "Invest", "Luxury", "Marketplace", "AirStay", "Rankings", "Inbox", "Profile", "Settings"]
        for name in apps {
            let root = ["tab-Phone", "phone-app-" + name]
            check("phone " + name, root)
            let inside = ["phone-app", "phone-home", "phone-tab", "profile-tab"]
            for first in children(of: root, limit: 2, skipping: inside) {
                check("phone \(name) > \(first)", root + [first])
                for second in children(of: root + [first], limit: 1, skipping: inside) {
                    check("phone \(name) > \(first) > \(second)", root + [first, second])
                }
            }
        }
    }

    private func keeps(_ door: String, _ path: [String], _ other: String, _ home: String) {
        if done("tab switch: \(door)") { return }
        guard reach(path) else { write("\(game)\ttab switch: \(door)\tNOT REACHED\t\t\t\t"); return }
        let before = page()
        let beforeShot = shot("tabs-\(door)-before")
        guard press("tab-" + other), press("tab-" + home) else { write("\(game)\ttab switch: \(door)\tno tab bar here\t\t\t\(before.label)\t\(beforeShot)"); return }
        let now = page()
        write("\(game)\ttab switch: \(door)\ttabs\t\(now.matches(before) ? "kept" : "WRONG: " + now.label)\t\t\(before.label)\t\(beforeShot) \(shot("tabs-\(door)-after"))")
    }

    private func walkTabs() {
        keeps("map list", ["tab-Map", "city-list"], "Home", "Map")
        keeps("map records", ["tab-Map", "build-overview-open", "city-records-open"], "Home", "Map")
        keeps("company Manage", ["home-company-*", "text:Manage"], "Phone", "Home")
        keeps("phone Bank", ["tab-Phone", "phone-app-Bank"], "Home", "Phone")
    }

    func testRichMap() { game = "rich"; walkMap() }
    func testRichCompany() { game = "rich"; walkCompany() }
    func testRichPhoneAndTabs() { game = "rich"; walkPhone(); walkTabs() }
    func testFreshMap() { game = "fresh"; walkMap() }
    func testFreshRest() { game = "fresh"; walkCompany(); walkPhone(); walkTabs() }
}
