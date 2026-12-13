import XCTest

final class LevelUpTour: LoopTourCase {
    static let ceiling = 60
    static let emptyLevelsToStop = 2
    static let minimumLevels = 5
    static let quietAfterUnlock: TimeInterval = 1.5

    func testMilestoneMoment() {
        foundFirstCompany()
        guard reachHome() != nil else { return }
        clearAttention()
        openTestEvent("celebration.trophy")
        let go: XCUIElement = app.buttons["moment-continue"]
        XCTAssertTrue(go.waitForExistence(timeout: LoopBudget.comprehension), "no milestone moment")
        sleep(2)
        shot("milestone-trophy")
        go.tap()
        openTestEvent("celebration.rank")
        let goRank: XCUIElement = app.buttons["moment-continue"]
        XCTAssertTrue(goRank.waitForExistence(timeout: LoopBudget.comprehension), "no rank moment")
        sleep(2)
        shot("milestone-rank")
        goRank.tap()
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
            let unlocks: [String] = collectUnlocks(quiet: Self.quietAfterUnlock)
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
