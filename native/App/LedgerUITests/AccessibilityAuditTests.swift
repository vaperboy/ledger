import XCTest

final class AccessibilityAuditTests: XCTestCase {
    var app: XCUIApplication!

    static let largestTextRoutes: [String] = ["home", "phone", "store", "app:bank", "app:luxury", "company:cafe", "seasonPass", "newCompany", "paywall"]

    static let routes: [String] = ["home", "group", "startups", "phone", "store", "app:bank", "stats", "app:market", "app:inbox", "app:news", "app:desk", "app:competition", "app:rankings", "world:overview", "app:airStay", "app:techPro", "app:atlas", "app:luxury", "app:marketplace", "app:auctions", "app:profile", "cabinet", "seasonPass", "company:cafe", "company:cafe:customers", "company:cardealer:salesMarket", "hire:cafe", "entity:0:boardroom", "suppliers", "newCompany", "paywall", "galleryStates"]

    static let auditTimedOut: Int = -56

    override func setUp() {
        continueAfterFailure = true
    }

    func launch(_ extra: [String]) {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments + ["-ui-calm"] + extra
        app.launch()
        let deadline = Date().addingTimeInterval(420)
        while Date() < deadline {
            if app.buttons["next-day"].exists || app.staticTexts["Net worth"].exists || app.otherElements["popup-card"].exists { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("Home not shown")
    }

    static let pageLimit: Int = 3

    var prompted = false

    var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    func open(_ route: String) {
        let daily = app.buttons["daily-continue"]
        if daily.exists { daily.tap() }
        app.open(URL(string: "ledger://test/open?route=" + route)!)
        if !prompted {
            prompted = true
            if springboard.buttons["Open"].waitForExistence(timeout: 5) { springboard.buttons["Open"].tap() }
        }
        Thread.sleep(forTimeInterval: 0.8)
        if daily.exists { daily.tap() }
        settle(route)
    }

    func settle(_ route: String) {
        let deadline = Date().addingTimeInterval(30)
        var last: Data = Data()
        var lastTree: String = ""
        var still = 0
        while Date() < deadline && still < 1 {
            if springboard.buttons["Open"].exists { springboard.buttons["Open"].tap() }
            let covered = springboard.alerts.count > 0 || app.state != .runningForeground
            let shot: Data = XCUIScreen.main.screenshot().pngRepresentation
            let tree: String? = (try? app.snapshot()).map { Self.describe($0) }
            still = !covered && tree != nil && shot == last && tree == lastTree ? still + 1 : 0
            last = shot
            lastTree = tree ?? ""
            if still < 1 { Thread.sleep(forTimeInterval: 0.3) }
        }
        XCTAssertEqual(still, 1, route + " did not settle")
    }

    func keepScreen(_ name: String) {
        let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screen.name = "ax-\(name).png"
        screen.lifetime = .keepAlways
        add(screen)
    }

    struct Port {
        let frame: CGRect
        let members: [any XCUIElementSnapshot]
    }

    struct Viewports {
        let ports: [Port]
        let fixed: [any XCUIElementSnapshot]
    }

    static func describe(_ node: any XCUIElementSnapshot) -> String {
        "\(node.elementType.rawValue)|\(node.identifier)|\(node.label)|\(String(describing: node.value))|\(String(format: "%.1f,%.1f,%.1f,%.1f", node.frame.minX, node.frame.minY, node.frame.width, node.frame.height))[" + node.children.map { describe($0) }.joined(separator: ",") + "]"
    }

    static func flatten(_ node: any XCUIElementSnapshot) -> [any XCUIElementSnapshot] {
        [node] + node.children.flatMap { flatten($0) }
    }

    static func key(_ node: any XCUIElementSnapshot) -> String {
        "\(node.elementType.rawValue)|\(node.identifier)|\(node.label)|\(NSCoder.string(for: node.frame))"
    }

    func viewports() throws -> Viewports {
        let all = Self.flatten(try app.snapshot())
        let card = all.first { $0.elementType == .other && $0.identifier == "popup-card" }
        let scope = card.map { Self.flatten($0) } ?? all
        let scrolls = scope.filter { $0.elementType == .scrollView && $0.frame.width > 1 && $0.frame.height > 1 }
        let ports = scrolls.map { Port(frame: $0.frame, members: Array(Self.flatten($0).dropFirst())) }
        let scrolled: Set<String> = Set(scrolls.flatMap { Self.flatten($0) }.map { Self.key($0) })
        return Viewports(ports: ports, fixed: all.filter { !scrolled.contains(Self.key($0)) })
    }

    func turnPage(_ route: String) -> Bool {
        guard let tall = try? viewports().ports.filter({ $0.frame.height > 200 && $0.frame.width > 200 }),
              let main = tall.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else { return false }
        let before: Data = XCUIScreen.main.screenshot().pngRepresentation
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let from = origin.withOffset(CGVector(dx: main.frame.midX, dy: main.frame.minY + main.frame.height * 0.85))
        let to = origin.withOffset(CGVector(dx: main.frame.midX, dy: main.frame.minY + main.frame.height * 0.2))
        from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.4)
        settle(route)
        return XCUIScreen.main.screenshot().pngRepresentation != before
    }

    func outsideViewport(_ element: XCUIElement, _ views: Viewports) -> Bool {
        let frame = element.frame
        let type = element.elementType
        let label = element.label
        let identifier = element.identifier
        func same(_ m: any XCUIElementSnapshot) -> Bool {
            let f = m.frame
            return m.elementType == type && m.label == label && m.identifier == identifier
                && abs(f.minX - frame.minX) < 0.5 && abs(f.minY - frame.minY) < 0.5 && abs(f.width - frame.width) < 0.5 && abs(f.height - frame.height) < 0.5
        }
        func holds(_ m: any XCUIElementSnapshot) -> Bool { same(m) || m.frame.insetBy(dx: -0.5, dy: -0.5).contains(frame) }
        func area(_ m: any XCUIElementSnapshot) -> CGFloat { same(m) ? -1 : m.frame.width * m.frame.height }
        let fixedHolder: CGFloat? = views.fixed.filter(holds).map(area).min()
        return views.ports.contains { (port: Port) -> Bool in
            guard !port.frame.insetBy(dx: -0.5, dy: -0.5).contains(frame),
                  let held = port.members.filter(holds).map(area).min() else { return false }
            return fixedHolder.map { held <= $0 } ?? true
        }
    }

    func ignorable(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        guard let element = issue.element else { return true }
        guard element.exists else { return false }
        let frame = element.frame
        if element.identifier.isEmpty && frame.width < 2 && frame.height < 2 { return true }
        return issue.auditType == .contrast && element.identifier.hasPrefix("states-")
    }

    static func chain(_ node: any XCUIElementSnapshot, _ target: CGRect, _ path: [String]) -> [String]? {
        let here: String = "\(node.elementType.rawValue):\(node.identifier):\(String(node.label.prefix(20)))"
        let f: CGRect = node.frame
        if abs(f.minX - target.minX) < 0.01 && abs(f.width - target.width) < 0.01 && abs(f.height - target.height) < 0.01 && node.children.isEmpty { return path + [here] }
        for child in node.children {
            if let found = chain(child, target, path + [here]) { return found }
        }
        return nil
    }

    func line(_ issue: XCUIAccessibilityAuditIssue) -> String {
        let element = issue.element.flatMap { (e: XCUIElement) -> XCUIElement? in e.exists ? e : nil }
        let frame = element.map { NSCoder.string(for: $0.frame) } ?? ""
        return "\(issue.auditType.rawValue)\t\(issue.compactDescription)\t\(element?.label ?? "")\t\(element?.identifier ?? "")\t\(frame)\t\(element.map { String($0.elementType.rawValue) } ?? "")"
    }

    func auditPage(_ types: XCUIAccessibilityAuditType) -> (lines: [String], failing: [String], clipped: Int) {
        var lines: [String] = []
        var failing: [String] = []
        var clipped = 0
        for attempt in 1...2 {
            lines = []
            failing = []
            clipped = 0
            do {
                let views: Viewports = try self.viewports()
                try app.performAccessibilityAudit(for: types) { issue in
                    let text: String = self.line(issue)
                    lines.append(text)
                    if self.ignorable(issue) { return true }
                    if let element = issue.element, element.exists, self.outsideViewport(element, views) {
                        clipped += 1
                    } else {
                        failing.append(text)
                        if let element = issue.element, element.exists, element.frame.height > 800, let root = try? self.app.snapshot(),
                           let path = Self.chain(root, element.frame, []) {
                            failing[failing.count - 1] += " path " + path.joined(separator: ">")
                        }
                    }
                    return true
                }
                break
            } catch {
                lines.append(String(describing: error))
                failing.append(String(describing: error))
                if (error as NSError).code != Self.auditTimedOut || attempt == 2 { break }
            }
        }
        return (lines, failing, clipped)
    }

    func audit(_ types: XCUIAccessibilityAuditType, routes: [String]) {
        for route in routes {
            open(route)
            var lines: [String] = []
            var failing: [String] = []
            var page = 0
            while true {
                keepScreen(page == 0 ? route : route + "-page\(page + 1)")
                let found = auditPage(types)
                lines.append(contentsOf: found.lines.map { "page \(page + 1)\t" + $0 })
                for text in found.failing where !failing.contains(text) { failing.append(text) }
                page += 1
                if found.clipped == 0 || page >= Self.pageLimit || !turnPage(route) { break }
            }
            let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
            attachment.name = "ax-\(route).txt"
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTAssertEqual(failing.count, 0, route + " | " + failing.joined(separator: " | ").replacingOccurrences(of: "\n", with: " "))
        }
    }

    func testAuditScreens() {
        launch([])
        audit([.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait], routes: Self.routes)
    }

    func testAuditLargestText() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        audit([.dynamicType, .textClipped], routes: Self.largestTextRoutes)
    }
}
