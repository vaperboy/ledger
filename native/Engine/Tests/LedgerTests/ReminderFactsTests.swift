import XCTest
import GameCore
import Countries
@testable import Businesses
@testable import Simulation

final class ReminderFactsTests: XCTestCase {
    func testRemindersAreAskedForOnTheThirdDayWithAnOpenBusiness() throws {
        var e = try ScenarioTests.engine()
        XCTAssertFalse(e.readyToAskForReminders)
        _ = ScenarioTests.start(&e, "cafe")
        let before = e.dayHistory.netWorth.count
        ScenarioTests.play(&e, days: max(0, 2 - before))
        XCTAssertFalse(e.readyToAskForReminders, "\(e.dayHistory.netWorth.count)")
        ScenarioTests.play(&e, days: 1)
        XCTAssertTrue(e.readyToAskForReminders, "\(e.dayHistory.netWorth.count)")
    }

    func testEveryReminderFactComesFromTheGame() throws {
        var e = try ScenarioTests.engine()
        _ = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 3)
        let facts = e.reminderFacts()
        XCTAssertFalse(facts.isEmpty)
        let level = e.playerLevel
        XCTAssertTrue(facts.contains("\(level.xpForNext - level.xpIntoLevel) XP left to level \(level.level + 1)."), "\(facts)")
        let sold = try XCTUnwrap(DayLoop.result(e.state)?.customers)
        XCTAssertEqual(facts.contains { $0.hasPrefix("You made \(sold) ") }, sold > 0, "\(facts)")
    }
}
