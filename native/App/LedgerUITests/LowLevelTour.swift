import XCTest

final class LowLevelTour: LoopTourCase {
    enum Place {
        case tab(String)
        case app(String)
    }

    static let topLevel = 7
    static let hintDelay: TimeInterval = 6
    static let quietAfterUnlock: TimeInterval = 1.5
    static let places: [String: Place] = ["Store": .tab("Store"), "Phone": .tab("Phone"), "Goals": .app("Goals"), "Bank": .app("Bank")]
    static let hintFlags: [String] = ["phone", "store", "newCompany", "ventures", "goals", "bank", "profile", "rankings", "insurance", "auctions",
                                      "marketplace", "techpro", "invest", "desk", "luxury"]
        .flatMap { (feature: String) -> [String] in ["-firstRun.tour.hint." + feature, "NO"] }

    override var launchFlags: [String] { Self.freshFlags + ["-ui-coach-unpaced"] + Self.hintFlags }

    private func bubbleUp() -> Bool { element("coach-bubble").exists }

    private func leave(_ place: Place) {
        if case .app = place, app.buttons["back-button"].exists { app.buttons["back-button"].tap() }
        let home: XCUIElement = app.buttons["tab-Home"]
        if home.waitForExistence(timeout: LoopBudget.comprehension) { home.tap() }
        waitFor("home returns", within: LoopBudget.comprehension, report: false) { element("next-day").exists }
    }

    private func visit(_ place: Place) -> Bool {
        switch place {
        case .tab(let title):
            let tab: XCUIElement = app.buttons["tab-" + title]
            guard tab.waitForExistence(timeout: LoopBudget.comprehension) else { return false }
            tab.tap()
            return true
        case .app(let title):
            let phone: XCUIElement = app.buttons["tab-Phone"]
            guard phone.waitForExistence(timeout: LoopBudget.comprehension) else { return false }
            phone.tap()
            let tile: XCUIElement = app.buttons["phone-app-" + title]
            guard tile.waitForExistence(timeout: LoopBudget.comprehension) else { return false }
            tile.tap()
            return true
        }
    }

    private func hintOnFirstVisit(_ title: String, _ place: Place) {
        guard visit(place) else {
            record(false, "\(title): the new element can be opened", "no tab or tile for it")
            return
        }
        let shown: Bool = waitFor("\(title): the hint shows on first visit", within: Self.hintDelay, { bubbleUp() }) != nil
        guard shown else { return }
        let words: String = element("coach-bubble").label
        record(!words.isEmpty, "\(title): the hint says something", words)
        shot("hint-" + title.lowercased().replacingOccurrences(of: " ", with: "-"))
        var taps = 0
        while taps < 4, app.buttons["coach-next"].exists {
            app.buttons["coach-next"].tap()
            taps += 1
            Thread.sleep(forTimeInterval: 0.5)
        }
        waitFor("\(title): the hint closes with Got it", within: LoopBudget.comprehension, { !bubbleUp() })
        leave(place)
        guard visit(place) else { return }
        let end: Date = Date().addingTimeInterval(LoopBudget.comprehension)
        while Date() < end, !bubbleUp() { Thread.sleep(forTimeInterval: 0.2) }
        record(!bubbleUp(), "\(title): the hint does not come back on the second visit", bubbleUp() ? element("coach-bubble").label : "quiet")
    }

    func testLevelOneToSeven() {
        foundFirstCompany()
        guard let arrived = reachHome() else { return }
        openTestEvent("tutorial.done")
        waitFor("home: the move card waits beside Next day", within: LoopBudget.comprehension, since: arrived) { element("home-decision-option-0").exists }
        clearAttention()
        record(!bubbleUp(), "level 1: no hint asks for attention", bubbleUp() ? element("coach-bubble").label : "clean")
        let startElements: Set<String> = navigationElements()
        note("level 1 shows \(startElements.count) elements: " + startElements.sorted().joined(separator: ", "))
        shot("level-1-home")
        guard playDay(1) != nil else { return }
        var known: Set<String> = startElements
        for level in 2...Self.topLevel {
            openTestEvent("level.up")
            let unlocks: [String] = collectUnlocks(quiet: Self.quietAfterUnlock)
            record(unlocks.count == 1, "level \(level): exactly one new element", unlocks.isEmpty ? "none" : unlocks.joined(separator: " | "))
            let now: Set<String> = navigationElements()
            let added: [String] = now.subtracting(known).sorted()
            known = now
            record(added.count <= 1, "level \(level): at most one new tab or app", added.isEmpty ? "none" : added.joined(separator: ", "))
            if let title = unlocks.first, let place = Self.places.first(where: { (p: (key: String, value: Place)) -> Bool in title.hasPrefix(p.key) }) {
                hintOnFirstVisit(place.key, place.value)
            }
            shot("level-\(level)")
            waitFor("level \(level): home shows the move card", within: LoopBudget.comprehension, report: false) { element("next-day").exists }
        }
    }
}
