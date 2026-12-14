import XCTest

enum SeededGame {
    static let flags: [String] = ["-showcase-level", "30", "-showcase-unlock-all"]
}

class TourCase: XCTestCase {
    var app: XCUIApplication!
    var extraLaunchArguments: [String] { [] }
    private var lastShot: Data?

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-showcase"] + SeededGame.flags + extraLaunchArguments
        app.launch()
    }

    func note(_ text: String) {
        let a = XCTAttachment(string: text)
        a.name = "note-" + String(text.prefix(40)).lowercased().filter { $0.isLetter || $0.isNumber }
        a.lifetime = .keepAlways
        add(a)
    }

    func shot(_ name: String) {
        let s = app.screenshot()
        let data = s.pngRepresentation
        if let last = lastShot, last == data { note("skipped \(name): same picture as the previous step"); return }
        lastShot = data
        let a = XCTAttachment(screenshot: s)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    @discardableResult
    func waitForHome(_ seconds: TimeInterval = 420) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        var found = false
        while !found && Date() < deadline {
            found = app.staticTexts["Net worth"].exists || app.staticTexts["NET WORTH"].exists || app.otherElements["popup-card"].exists
            if !found { Thread.sleep(forTimeInterval: 1) }
        }
        let later = app.buttons["alarm-choice-0"].firstMatch
        if later.waitForExistence(timeout: 2) { later.tap(); sleep(1) }
        return found
    }
}

extension XCUIApplication {
    func leaveToRoot(tries: Int = 6) {
        var n = 0
        while n < tries && !buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tab-'")).firstMatch.exists {
            let back: XCUIElement = buttons["back-button"].firstMatch
            guard back.exists && back.isHittable else { return }
            back.tap()
            Thread.sleep(forTimeInterval: 0.8)
            n += 1
        }
    }
}

extension XCUIElement {
    func tapConfirming(_ app: XCUIApplication) {
        tap()
        let go: XCUIElement = app.buttons["confirm-go"]
        if go.waitForExistence(timeout: 3) { go.tap() }
    }
}
