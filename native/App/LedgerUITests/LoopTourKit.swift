import XCTest

enum LoopBudget {
    static let feedback: TimeInterval = 0.1
    static let result: TimeInterval = 4
    static let drop: TimeInterval = 9
    static let comprehension: TimeInterval = 3
    static let resultShortest: TimeInterval = 1.5
    static let resultLongest: TimeInterval = 6
    static let resultGone: TimeInterval = 12
    static let screen: TimeInterval = 30
    static let founding: TimeInterval = 90
}

struct LoopDay {
    var number: Int
    var effect: String
    var dropSeen: Bool
}

class LoopTourCase: XCTestCase {
    static let freshFlags: [String] = ["-showcase", "-showcase-no-game", "-ui-no-prompts"]
    static let founderSteps: [String] = ["start-new", "terms-accept", "avatar-continue", "founder-next-name", "country-UK", "founder-start"]
    static let foundingSteps: [String] = ["new-company-start", "new-company-review", "new-company-pay"]
    static let fallbackSteps: [String: String] = ["country-UK": "country-NO"]
    static let optionalSteps: Set<String> = ["terms-accept"]
    static let dismissButtons: [String] = ["moment-continue", "alarm-choice-0", "alert-continue", "report-continue", "coach-next", "popup-close", "confirm-cancel"]

    var app: XCUIApplication!
    var queryCost: TimeInterval = 0
    var answeredMove: String = ""
    let log = TourLogStore.shared
    private var lastShot: Data?

    var launchFlags: [String] { Self.freshFlags }

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = launchFlags
        app.launch()
    }

    override class func tearDown() {
        TourLogStore.shared.finish()
        super.tearDown()
    }

    func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func buttons(prefix: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
    }

    func seconds(since start: Date) -> TimeInterval { Date().timeIntervalSince(start) }

    func text(_ t: TimeInterval) -> String { t.formatted(.number.precision(.fractionLength(2))) + " s" }

    func record(_ ok: Bool, _ name: String, _ detail: String) {
        log.record(ok ? .pass : .fail, name, detail)
        if !ok { XCTFail("\(name): \(detail)") }
    }

    func note(_ line: String) { log.note(line) }

    func shot(_ name: String) {
        let s: XCUIScreenshot = app.screenshot()
        let data: Data = s.pngRepresentation
        if data == lastShot { return }
        lastShot = data
        let a: XCTAttachment = XCTAttachment(screenshot: s)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    @discardableResult
    func waitFor(_ name: String, within limit: TimeInterval, since start: Date = Date(), report: Bool = true, _ condition: () -> Bool) -> TimeInterval? {
        while true {
            if condition() {
                let took: TimeInterval = seconds(since: start)
                if report { record(true, name, "\(text(took)) of \(text(limit))") }
                return took
            }
            if seconds(since: start) >= limit {
                if report { record(false, name, "not there after \(text(limit))") }
                return nil
            }
            Thread.sleep(forTimeInterval: 0.02)
        }
    }

    func calibrateQueryCost(on id: String) {
        let target: XCUIElement = element(id)
        var samples: [TimeInterval] = []
        for _ in 0..<7 {
            let start: Date = Date()
            _ = target.exists
            samples.append(seconds(since: start))
        }
        samples.sort()
        queryCost = samples[samples.count / 2]
        note("one element query takes \(text(queryCost)); subtracted from every feedback reading")
    }

    @discardableResult
    func tapWithFeedback(_ name: String, tap: () -> Void, feedback: () -> Bool) -> TimeInterval {
        tap()
        let returned: Date = Date()
        let seen: TimeInterval? = waitFor(name, within: LoopBudget.feedback + queryCost * 3, since: returned, report: false, feedback)
        let late: TimeInterval = max(0, (seen ?? .infinity) - queryCost)
        record(late <= LoopBudget.feedback, "\(name): feedback within \(text(LoopBudget.feedback))", seen.map { "seen \(text($0)) after the tap returned, \(text(late)) net of the query" } ?? "no feedback after the tap")
        return late
    }

    func attention() -> [String] {
        Self.dismissButtons.filter { (id: String) -> Bool in element(id).exists }
    }

    @discardableResult
    func clearAttention() -> Int {
        var closed = 0
        for id in Self.dismissButtons {
            let button: XCUIElement = app.buttons[id].firstMatch
            guard button.exists, button.isHittable else { continue }
            button.tap()
            closed += 1
            Thread.sleep(forTimeInterval: 0.4)
        }
        return closed
    }

    func unlockTitles() -> [String] {
        let marked: NSPredicate = NSPredicate(format: "label CONTAINS[c] 'unlocked'")
        let found: XCUIElementQuery = app.staticTexts.matching(marked)
        return (0..<found.count).map { (i: Int) -> String in found.element(boundBy: i).label }
    }

    func identifiers(_ query: XCUIElementQuery) -> [String] {
        (0..<query.count).map { (i: Int) -> String in query.element(boundBy: i).identifier }
    }

    func collectUnlocks(quiet: TimeInterval) -> [String] {
        var titles: [String] = []
        var deadline: Date = Date().addingTimeInterval(LoopBudget.result)
        while Date() < deadline {
            guard let title = unlockTitles().first else {
                Thread.sleep(forTimeInterval: 0.1)
                continue
            }
            titles.append(title)
            shot("unlock-\(titles.count)")
            clearAttention()
            waitFor("unlock card closes", within: LoopBudget.comprehension, report: false) { unlockTitles().isEmpty }
            deadline = Date().addingTimeInterval(quiet)
        }
        return titles
    }

    func navigationElements() -> Set<String> {
        var found: Set<String> = Set(identifiers(buttons(prefix: "tab-")))
        let phone: XCUIElement = app.buttons["tab-Phone"]
        guard phone.exists, phone.isHittable else { return found }
        phone.tap()
        waitFor("phone apps show", within: LoopBudget.comprehension, report: false) { buttons(prefix: "phone-app-").count > 0 }
        found.formUnion(identifiers(buttons(prefix: "phone-app-")))
        clearAttention()
        let home: XCUIElement = app.buttons["tab-Home"]
        if home.exists { home.tap() }
        waitFor("home returns", within: LoopBudget.comprehension, report: false) { element("next-day").exists }
        return found
    }

    func foundFirstCompany() {
        chooseFounderProfile()
        foundOnHome()
    }

    func chooseFounderProfile() {
        for id in Self.founderSteps {
            let button: XCUIElement = app.buttons[id]
            let patience: TimeInterval = Self.optionalSteps.contains(id) ? 4 : LoopBudget.screen
            var present: Bool = button.waitForExistence(timeout: patience)
            var swipes: Int = 0
            while !present && !Self.optionalSteps.contains(id) && id.hasPrefix("country-") && swipes < 10 {
                app.swipeUp(velocity: .slow)
                swipes += 1
                present = button.exists && button.isHittable
            }
            if !present, let swap = Self.fallbackSteps[id], app.buttons[swap].exists || app.buttons[swap].waitForExistence(timeout: 4) {
                var tries: Int = 0
                while !app.buttons[swap].isHittable && tries < 8 {
                    app.swipeDown(velocity: .fast)
                    tries += 1
                }
                tries = 0
                while !app.buttons[swap].isHittable && tries < 8 {
                    app.swipeUp(velocity: .slow)
                    tries += 1
                }
                app.buttons[swap].tap()
                continue
            }
            guard present else {
                if Self.optionalSteps.contains(id) { continue }
                record(false, "founding: \(id)", "not shown within \(text(patience))")
                return
            }
            button.tap()
        }
    }

    func chooseFirstTrade() -> Bool {
        let choosable: NSPredicate = NSPredicate(format: "identifier BEGINSWITH 'trade-' AND NOT label CONTAINS 'not available'")
        let card: XCUIElement = app.buttons.matching(choosable).firstMatch
        guard card.waitForExistence(timeout: LoopBudget.screen) else {
            record(false, "founding: a trade can be chosen", "no trade card within \(text(LoopBudget.screen))")
            return false
        }
        card.tap()
        let open: XCUIElement = app.buttons["first-trade-open"]
        guard open.waitForExistence(timeout: 2) else { return true }
        var tries: Int = 0
        while !open.isHittable && tries < 6 { app.swipeUp(velocity: .slow); tries += 1 }
        open.tap()
        return true
    }

    func foundOnHome() {
        let start: XCUIElement = app.buttons["home-start-business"]
        guard start.waitForExistence(timeout: LoopBudget.founding) else {
            record(false, "founding: Start a business is on Home", "not shown within \(text(LoopBudget.founding))")
            return
        }
        start.tap()
        guard chooseFirstTrade() else { return }
        for id in Self.foundingSteps {
            if id == "new-company-pay" { app.walkToFoundingSign() }
            if id == "new-company-review" { app.leaveFoundingMap() }
            let button: XCUIElement = app.buttons[id]
            guard waitFor("founding: \(id) is ready", within: LoopBudget.screen, { button.exists && button.isEnabled }) != nil else { return }
            button.tap()
        }
        let moment: XCUIElement = app.buttons["founding-continue"]
        if moment.waitForExistence(timeout: LoopBudget.founding) { moment.tap() }
    }

    @discardableResult
    func reachHome() -> Date? {
        guard waitFor("home: Next day is on screen", within: LoopBudget.founding, { element("next-day").exists }) != nil else { return nil }
        let arrived: Date = Date()
        shot("home-first")
        return arrived
    }

    func openTestEvent(_ name: String) {
        app.open(URL(string: "ledger://test/event?name=" + name)!)
        let open: XCUIElement = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        if open.waitForExistence(timeout: 2) { open.tap() }
    }

    func homeHoldsNoDecision() -> Bool {
        !element("home-decision-option-0").exists && !element("decision-panel").exists && !element("home-decisions-waiting").exists
    }

    func answerDecision(_ label: String) -> Bool {
        let stage: XCUIElement = app.buttons["alarm-choice-0"]
        if stage.waitForExistence(timeout: 2) {
            record(!element("decision-panel").exists, "\(label): a serious event comes alone on the full-screen stage", element("decision-panel").exists ? "the card shows beside it" : "alone")
            stage.tap()
            waitFor("\(label): the full-screen event closes", within: LoopBudget.result, report: false) { !stage.exists }
        }
        let answer: XCUIElement = app.buttons["home-decision-option-0"]
        guard answer.waitForExistence(timeout: LoopBudget.comprehension) else {
            record(false, "\(label): the day's move comes after the day report", "no move button within \(text(LoopBudget.comprehension))")
            return false
        }
        answeredMove = answer.label.components(separatedBy: ",")[0].trimmingCharacters(in: .whitespaces)
        tapWithFeedback("\(label): answer tap", tap: { answer.tap() }, feedback: { !answer.isHittable || !answer.exists })
        if app.buttons["home-decision-confirm"].waitForExistence(timeout: 2) { app.buttons["home-decision-confirm"].tap() }
        if app.buttons["decision-next"].waitForExistence(timeout: 2) { app.buttons["decision-next"].tap() }
        let taken: Bool = waitFor("\(label): the card takes the answer", within: LoopBudget.result, { element("next-day").exists && !element("home-decision-option-0").exists }) != nil
        let leftover: String = ["event-toast", "decision-result"].first { (id: String) -> Bool in element(id).exists } ?? ""
        record(leftover.isEmpty, "\(label): nothing shows after the answer", leftover.isEmpty ? "clean" : leftover)
        return taken
    }

    func playDay(_ number: Int) -> LoopDay? {
        let label: String = "day \(number)"
        record(homeHoldsNoDecision(), "\(label): no decision card on Home", "a decision card is on Home")
        let nextDay: XCUIElement = app.buttons["next-day"]
        guard waitFor("\(label): Next day is ready", within: LoopBudget.comprehension, { nextDay.exists && nextDay.isEnabled }) != nil else { return nil }
        let cover: XCUIElement = element("next-day-cover")
        let report: XCUIElement = element("day-report")
        let begin: Date = Date()
        tapWithFeedback("\(label): Next day tap", tap: { nextDay.tap() }, feedback: { !nextDay.isEnabled || cover.exists || report.exists })
        guard waitFor("\(label): the cover appears at once", within: LoopBudget.comprehension, since: begin, { cover.exists || report.exists }) != nil else { return nil }
        shot("\(label)-cover")
        guard waitFor("\(label): the day report opens", within: LoopBudget.result, since: begin, { report.exists }) != nil else { return nil }
        let opened: TimeInterval = seconds(since: begin)
        record(opened >= DayCoverBudget.shortest && opened <= DayCoverBudget.longest, "\(label): the cover stays about 2 seconds", text(opened))
        shot("\(label)-report")
        record(element("day-report-total").exists && element("day-report-balance").exists, "\(label): the report shows the day total and the account balance", "missing total or balance")
        let headline: String = element("day-report-total").exists ? element("day-report-total").label : ""
        app.buttons["report-continue"].tap()
        let gone: Bool = waitFor("\(label): the day report closes", within: LoopBudget.result, report: false) { !report.exists } != nil
        record(gone, "\(label): the day report closes back to Home", gone ? "" : "day-report still up")
        guard answerDecision(label) else { return nil }
        note("\(label): \(headline)")
        shot("\(label)-after")
        return LoopDay(number: number, effect: headline, dropSeen: false)
    }
}

enum DayCoverBudget {
    static let shortest: TimeInterval = 1.5
    static let longest: TimeInterval = 6
}

extension XCUIApplication {
    func walkToFoundingSign() {
        leaveFoundingMap()
        for _ in 0..<6 {
            if buttons["new-company-pay"].exists { break }
            let next: XCUIElement = buttons["new-company-review"]
            guard next.waitForExistence(timeout: 10) else { break }
            next.tap()
            Thread.sleep(forTimeInterval: 0.6)
        }
        signFounding()
    }

    func leaveFoundingMap() {
        let list: XCUIElement = buttons["founding-map-list"]
        if list.waitForExistence(timeout: 4) { list.tap() }
        takeFirstPlace()
    }

    func takeFirstPlace() {
        let next: XCUIElement = buttons["new-company-review"]
        guard next.waitForExistence(timeout: 4), !next.isEnabled else { return }
        let row: XCUIElement = buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'premises-' AND enabled == true")).firstMatch
        guard row.waitForExistence(timeout: 4) else { return }
        row.tap()
        let rent: XCUIElement = buttons["place-rent"]
        if rent.waitForExistence(timeout: 4) { rent.tap() }
        Thread.sleep(forTimeInterval: 0.6)
    }

    func signFounding() {
        let pad: XCUIElement = descendants(matching: .any).matching(identifier: "signature-pad").firstMatch
        let screenHeight: CGFloat = windows.firstMatch.frame.height
        for _ in 0..<8 {
            if pad.exists && pad.isHittable && pad.frame.maxY < screenHeight - 60 && pad.frame.minY > 110 { break }
            let margin: XCUICoordinate = windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.7))
            margin.press(forDuration: 0.05, thenDragTo: windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.35)))
        }
        guard pad.exists else { return }
        let from: XCUICoordinate = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.35))
        let to: XCUICoordinate = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.65))
        from.press(forDuration: 0.05, thenDragTo: to)
        Thread.sleep(forTimeInterval: 0.4)
    }
}
