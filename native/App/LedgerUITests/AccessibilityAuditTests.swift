import XCTest

final class AccessibilityAuditTests: XCTestCase {
    var app: XCUIApplication!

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

    func open(_ route: String) {
        let daily = app.buttons["daily-continue"]
        if daily.exists { daily.tap() }
        app.open(URL(string: "ledger://test/open?route=" + route)!)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if springboard.buttons["Open"].waitForExistence(timeout: 5) { springboard.buttons["Open"].tap() }
        Thread.sleep(forTimeInterval: 1.5)
        if daily.exists { daily.tap() }
        settle(springboard, route)
    }

    func settle(_ springboard: XCUIApplication, _ route: String) {
        let deadline = Date().addingTimeInterval(30)
        var last: Data = Data()
        var lastTree: String = ""
        var still = 0
        while Date() < deadline && still < 2 {
            if springboard.buttons["Open"].exists { springboard.buttons["Open"].tap() }
            let covered = springboard.alerts.count > 0 || app.state != .runningForeground
            let shot: Data = XCUIScreen.main.screenshot().pngRepresentation
            let tree: String = app.debugDescription.replacingOccurrences(of: "0x[0-9a-fA-F]+", with: "", options: .regularExpression)
            still = !covered && shot == last && tree == lastTree ? still + 1 : 0
            last = shot
            lastTree = tree
            if still < 2 { Thread.sleep(forTimeInterval: 0.5) }
        }
        XCTAssertEqual(still, 2, route + " did not settle")
        let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screen.name = "ax-\(route).png"
        screen.lifetime = .keepAlways
        add(screen)
    }

    func ignorable(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        guard let element = issue.element else { return true }
        let frame = element.frame
        if element.identifier.isEmpty && frame.width < 2 && frame.height < 2 { return true }
        if issue.auditType == .contrast && element.identifier.hasPrefix("states-") { return true }
        return false
    }

    func line(_ issue: XCUIAccessibilityAuditIssue) -> String {
        let element = issue.element
        let frame = element.map { NSCoder.string(for: $0.frame) } ?? ""
        return "\(issue.auditType.rawValue)\t\(issue.compactDescription)\t\(element?.label ?? "")\t\(element?.identifier ?? "")\t\(frame)\t\(element.map { String($0.elementType.rawValue) } ?? "")"
    }

    func audit(_ types: XCUIAccessibilityAuditType) {
        for route in Self.routes {
            open(route)
            var lines: [String] = []
            var failing: Int = 0
            for attempt in 1...2 {
                lines = []
                failing = 0
                do {
                    try app.performAccessibilityAudit(for: types) { issue in
                        lines.append(self.line(issue))
                        if !self.ignorable(issue) { failing += 1 }
                        return true
                    }
                    break
                } catch {
                    lines.append(String(describing: error))
                    failing += 1
                    if (error as NSError).code != Self.auditTimedOut || attempt == 2 { break }
                }
            }
            let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
            attachment.name = "ax-\(route).txt"
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTAssertEqual(failing, 0, route + " | " + lines.joined(separator: " | ").replacingOccurrences(of: "\n", with: " "))
        }
    }

    func testAuditScreens() {
        launch([])
        audit([.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
    }

    func testAuditLargestText() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        audit([.dynamicType, .textClipped])
    }
}
