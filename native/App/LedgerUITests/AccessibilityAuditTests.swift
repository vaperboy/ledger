import XCTest

final class AccessibilityAuditTests: XCTestCase {
    var app: XCUIApplication!

    static let largestTextRoutes: [String] = ["home", "phone", "store", "app:bank", "app:luxury", "company:cafe", "seasonPass", "newCompany", "paywall"]

    static let routes: [String] = ["home", "group", "phone", "store", "app:bank", "stats", "app:market", "app:inbox", "app:news", "app:competition", "app:rankings", "world:overview", "app:airStay", "app:techPro", "app:atlas", "app:luxury", "app:marketplace", "app:auctions", "app:profile", "seasonPass", "company:cafe", "company:cafe:customers", "company:cardealer:salesMarket", "hire:cafe", "entity:0:boardroom", "suppliers", "newCompany", "paywall", "galleryStates"]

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
        let barTop: CGFloat?
        let popup: CGRect?
    }

    static let largestBodyAreaPerLetter: CGFloat = 1700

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
        let bar = card == nil ? all.filter { $0.elementType == .button && $0.identifier.hasPrefix("tab-") && $0.frame.minY > app.frame.height * 0.7 } : []
        return Viewports(ports: ports, fixed: all.filter { !scrolled.contains(Self.key($0)) }, barTop: bar.map(\.frame.minY).min(), popup: card?.frame)
    }

    func covered(_ element: XCUIElement, _ views: Viewports) -> Bool {
        let frame = element.frame
        if let popup = views.popup { return !popup.intersects(frame) }
        guard let top = views.barTop, frame.maxY > top else { return false }
        return views.ports.contains { (port: Port) -> Bool in
            port.members.contains { $0.elementType == element.elementType && $0.label == element.label && abs($0.frame.minY - frame.minY) < 0.5 && abs($0.frame.minX - frame.minX) < 0.5 }
        }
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
        if issue.auditType == .dynamicType, !element.label.isEmpty,
           frame.width * frame.height / CGFloat(element.label.count) >= Self.largestBodyAreaPerLetter { return true }
        return issue.auditType == .contrast && element.identifier.hasPrefix("states-")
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
                    if let element = issue.element, element.exists, self.outsideViewport(element, views) || self.covered(element, views) {
                        clipped += 1
                    } else {
                        failing.append(text)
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

    static let narrowWidth: CGFloat = 320

    static let moreLargestTextRoutes: [String] = ["group", "app:market", "app:marketplace"]

    func testAuditLargestTextMore() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        audit([.dynamicType, .textClipped], routes: Self.moreLargestTextRoutes)
    }

    static func sideways(_ node: any XCUIElementSnapshot, screenHeight: CGFloat) -> Bool {
        node.elementType == .scrollView && (node.identifier == "season-track" || node.frame.height < screenHeight * 0.4)
    }

    static func tooWide(_ node: any XCUIElementSnapshot, column: CGRect, screenHeight: CGFloat) -> [String] {
        if sideways(node, screenHeight: screenHeight) { return [] }
        var found: [String] = []
        let frame: CGRect = node.frame
        let read: [XCUIElement.ElementType] = [.staticText, .button, .textField, .switch]
        if read.contains(node.elementType), frame.width > 1, frame.height > 1, frame.maxY > 0, frame.minY < screenHeight {
            let crossesLeft: Bool = frame.minX < column.minX - 1 && frame.maxX > column.minX + 1
            let crossesRight: Bool = frame.minX < column.maxX - 1 && frame.maxX > column.maxX + 1
            if frame.width > column.width + 1 || crossesLeft || crossesRight {
                found.append("\(node.identifier) \(node.label) \(NSCoder.string(for: frame))")
            }
        }
        return found + node.children.flatMap { tooWide($0, column: column, screenHeight: screenHeight) }
    }

    func checkNarrow(_ routes: [String]) {
        launch(["-ui-width", String(Int(Self.narrowWidth))])
        let screen: CGRect = app.frame
        let column = CGRect(x: screen.midX - Self.narrowWidth / 2, y: 0, width: Self.narrowWidth, height: screen.height)
        for route in routes {
            open(route)
            keepScreen("narrow-" + route)
            guard let tree = try? app.snapshot() else {
                XCTFail(route + " gave no snapshot")
                continue
            }
            let found: [String] = Self.tooWide(tree, column: column, screenHeight: screen.height)
            XCTAssertEqual(found.count, 0, route + " is wider than 320 points | " + found.joined(separator: " | "))
        }
    }

    func testNarrowWidthFirst() {
        checkNarrow(Array(Self.routes.prefix(10)))
    }

    func testNarrowWidthSecond() {
        checkNarrow(Array(Self.routes.dropFirst(10).prefix(10)))
    }

    func testNarrowWidthThird() {
        checkNarrow(Array(Self.routes.dropFirst(20)))
    }
}
