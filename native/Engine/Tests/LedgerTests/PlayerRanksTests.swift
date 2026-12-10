import XCTest
import GameCore
@testable import Simulation

final class PlayerRanksTests: XCTestCase {
    func testRanksClimbAllTheWayToTheTopLevelWithNoLongGaps() {
        let levels: [Int] = PlayerRanks.all.map(\.level)
        XCTAssertEqual(levels.first, 1)
        XCTAssertEqual(levels.last, PlayerLevel.maxLevel)
        XCTAssertEqual(levels, levels.sorted())
        XCTAssertEqual(Set(levels).count, levels.count)
        for (a, b) in zip(levels, levels.dropFirst()) { XCTAssertLessThanOrEqual(b - a, 10, "\(a) to \(b)") }
        XCTAssertGreaterThanOrEqual(levels.filter { $0 >= 30 }.count, 8, "titles keep coming after level 30")
        XCTAssertEqual(PlayerRanks.all[PlayerRanks.hallOfFameIndex].level, 40)
    }

    func testTheLevelsAfterThirtyKeepHandingOutOutfits() {
        for level in Array(31...37) + [40, 50, 52, 54, 56, 58] { XCTAssertNotNil(LevelRewards.reward(at: level)?.outfit, "level \(level)") }
    }

    func testCrossingARankLevelCelebratesTheNewTitleAndNamesTheNextOne() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5)
        _ = e.takeCelebrations()
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(40) - PlayerLevel.info(s).xp) }
        XCTAssertEqual(e.playerLevel.level, 40)
        XCTAssertEqual(e.playerRank.title, "Mogul")
        XCTAssertTrue(e.inHallOfFame)
        let rank = try XCTUnwrap(e.pendingCelebrations.first { $0.title == "New rank: Mogul" })
        XCTAssertEqual(rank.detail, "Next: Tycoon at level 50")
        XCTAssertEqual(e.pendingCelebrations.filter { $0.title.hasPrefix("New rank") }.count, 1, "one jump shows only the highest rank reached")
    }
}
