import XCTest

final class LevelUpTour: LoopTourCase {
    static let ceiling = 60
    static let emptyLevelsToStop = 2
    static let minimumLevels = 5
    static let quietAfterUnlock: TimeInterval = 1.5

    private func unlockTitles() -> [String] {
        let marked: NSPredicate = NSPredicate(format: "label CONTAINS[c] 'unlocked'")
        let found: XCUIElementQuery = app.staticTexts.matching(marked)
        return (0..<found.count).map { (i: Int) -> String in found.element(boundBy: i).label }
    }

    private func identifiers(_ query: XCUIElementQuery) -> [String] {
        (0..<query.count).map { (i: Int) -> String in query.element(boundBy: i).identifier }
    }

    private func collectUnlocks() -> [String] {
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
            deadline = Date().addingTimeInterval(Self.quietAfterUnlock)
        }
        return titles
    }

    private func navigationElements() -> Set<String> {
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

    func testOneElementPerLevel() {
        foundFirstCompany()
        guard reachHome() != nil else { return }
        clearAttention()
        var known: Set<String> = navigationElements()
        note("level 1 shows \(known.count) elements: " + known.sorted().joined(separator: ", "))
        var empty = 0
        var checked = 0
        for level in 2...Self.ceiling {
            openTestEvent("level.up")
            let unlocks: [String] = collectUnlocks()
            let now: Set<String> = navigationElements()
            let added: [String] = now.subtracting(known).sorted()
            known = now
            if unlocks.isEmpty {
                empty += 1
                note("level \(level): nothing new")
                if empty >= Self.emptyLevelsToStop { break }
                continue
            }
            empty = 0
            checked += 1
            record(unlocks.count == 1, "level \(level): exactly one new element", unlocks.joined(separator: " | "))
            record(added.count <= 1, "level \(level): at most one new tab or app", added.isEmpty ? "none" : added.joined(separator: ", "))
            shot("level-\(level)")
        }
        record(checked >= Self.minimumLevels, "levels checked", "\(checked) levels each unlocked something")
    }
}
