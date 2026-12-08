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
    static let founderSteps: [String] = ["start-new", "terms-accept", "avatar-continue", "founder-next-name", "country-GB", "founder-next-country",
                                         "trade-cafe", "trade-open", "setup-next"]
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
        for id in Self.founderSteps {
            let button: XCUIElement = app.buttons[id]
            let patience: TimeInterval = Self.optionalSteps.contains(id) ? 4 : LoopBudget.screen
            guard button.waitForExistence(timeout: patience) else {
                if Self.optionalSteps.contains(id) { continue }
                record(false, "founding: \(id)", "not shown within \(text(patience))")
                return
            }
            button.tap()
        }
        let sign: XCUIElement = app.buttons["setup-start"]
        guard sign.waitForExistence(timeout: LoopBudget.screen) else {
            record(false, "founding: setup-start", "not shown within \(text(LoopBudget.screen))")
            return
        }
        sign.press(forDuration: 1.6)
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

    func answerDecision(_ label: String) -> Bool {
        let answer: XCUIElement = app.buttons["home-decision-option-0"]
        guard answer.waitForExistence(timeout: LoopBudget.comprehension) else {
            record(false, "\(label): the day's move waits on Home", "no move button within \(text(LoopBudget.comprehension))")
            return false
        }
        answeredMove = answer.label.components(separatedBy: ",")[0].trimmingCharacters(in: .whitespaces)
        tapWithFeedback("\(label): answer tap", tap: { answer.tap() }, feedback: { !answer.isHittable || !answer.exists })
        return waitFor("\(label): the card takes the answer", within: LoopBudget.result, { element("next-day").exists && !element("home-decision-option-0").exists }) != nil
    }

    func resultLooksAlive(_ card: XCUIElement) -> Bool {
        var frames: [Data] = []
        for _ in 0..<3 {
            guard card.exists else { break }
            frames.append(card.screenshot().pngRepresentation)
            Thread.sleep(forTimeInterval: 0.15)
        }
        return Set(frames).count > 1
    }

    func dropRevealed(card: XCUIElement, baseHeight: CGFloat) -> Bool {
        if element("day-event-take").exists { return true }
        guard card.exists else { return false }
        let marked: NSPredicate = NSPredicate(format: "identifier BEGINSWITH 'day-drop' OR label BEGINSWITH 'Box,' OR label ENDSWITH ' gold'")
        if card.descendants(matching: .any).matching(marked).firstMatch.exists { return true }
        return card.frame.height > baseHeight + 24
    }

    func customersFigure(_ card: XCUIElement) -> String? {
        let figure: XCUIElement = card.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Customers'")).firstMatch
        return figure.exists ? figure.label : nil
    }

    func playDay(_ number: Int) -> LoopDay? {
        let label: String = "day \(number)"
        guard answerDecision(label) else { return nil }
        let nextDay: XCUIElement = app.buttons["next-day"]
        guard waitFor("\(label): Next day is ready", within: LoopBudget.comprehension, { nextDay.exists && nextDay.isEnabled }) != nil else { return nil }
        let card: XCUIElement = element("day-result")
        let today: XCUIElement = element("day-today")
        let before: String? = today.exists ? customersFigure(today) : nil
        let begin: Date = Date()
        tapWithFeedback("\(label): Next day tap", tap: { nextDay.tap() }, feedback: { !nextDay.isEnabled || card.exists })
        guard let shown = waitFor("\(label): live result", within: LoopBudget.result, since: begin, { card.exists }) else { return nil }
        let first: String = customersFigure(card) ?? ""
        record(resultLooksAlive(card), "\(label): customers and cash tick live", "the result card changes between frames")
        let effectLine: XCUIElement = element("day-effect")
        guard waitFor("\(label): the move's effect is named", within: LoopBudget.result, since: begin, { effectLine.exists }) != nil else { return nil }
        let effect: String = effectLine.label
        record(!effect.isEmpty && !effect.localizedCaseInsensitiveContains("nothing"), "\(label): effect line says something", effect)
        record(!answeredMove.isEmpty && effect.localizedCaseInsensitiveContains(answeredMove), "\(label): the result names the move", "move '\(answeredMove)', result '\(effect)'")
        let baseHeight: CGFloat = card.frame.height
        var dropAt: TimeInterval?
        let closed: TimeInterval? = waitFor("\(label): result closes", within: LoopBudget.resultGone, since: begin, report: false) {
            if dropAt == nil, dropRevealed(card: card, baseHeight: baseHeight) { dropAt = seconds(since: begin) }
            if element("day-event-skip").exists { app.buttons["day-event-skip"].tap() }
            return !card.exists
        }
        guard let closed else {
            record(false, "\(label): result closes", "still up after \(text(LoopBudget.resultGone))")
            return nil
        }
        let report: XCUIElement = element("day-report")
        if waitFor("\(label): the day report opens", within: LoopBudget.result, report: false, { report.exists }) != nil {
            shot("\(label)-report")
            app.buttons["report-continue"].tap()
            let gone: Bool = waitFor("\(label): the day report closes", within: LoopBudget.result, report: false) { !report.exists } != nil
            record(gone, "\(label): the day report closes back to Home", gone ? "" : "day-report still up")
        } else {
            note("\(label): no day report")
        }
        let after: String = customersFigure(today) ?? ""
        record(today.exists && after.contains(where: { $0.isNumber }), "\(label): the day's result stays on Home", today.exists ? after : "no day-today card")
        let flashed: Bool = first.hasPrefix("0") && !(before?.hasPrefix("0") ?? false) && !after.hasPrefix("0")
        record(!flashed, "\(label): the result never flashes zero figures", "before '\(before ?? "none")', first '\(first)', after '\(after)'")
        let played: TimeInterval = closed - shown
        record(played >= LoopBudget.resultShortest && played <= LoopBudget.resultLongest, "\(label): result plays about 3 seconds", text(played))
        if let dropAt { record(dropAt <= LoopBudget.drop, "\(label): drop reveal", "\(text(dropAt)) after the tap") } else { note("\(label): no drop") }
        note("\(label): \(effect)")
        shot("\(label)-after")
        return LoopDay(number: number, effect: effect, dropSeen: dropAt != nil)
    }
}
