import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class GoalClaimsTests: XCTestCase {
    private func game() throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7, story: .fresh, tradeID: "cafe", companyName: "Test")
    }

    func testLadderGoalWaitsThenPaysOnceWithAPerkAndNoCash() throws {
        var e = try game()
        let cur = e.homeCurrency
        e.update { s, _, _ in
            s.rest["ldr"] = .object(["done": .object([:])])
            s.rest["reports"] = .object([ReportKind.week.storeKey: .array([.object([:])])])
            XCTAssertEqual(PlayerGoals.ladderSweep(&s, currency: cur), ["M1"])
        }
        XCTAssertEqual(PlayerGoals.ladder(e.state)?.first { $0.id == "M1" }?.unclaimed, true)
        XCTAssertTrue(Gates.goalDone(e.state, 1), "finishing still counts for the gates")
        XCTAssertEqual(e.claimableGoals.map(\.goalID), ["M1"])
        let credit = e.state.credit, cash = e.state.cash, statement = e.state.statement.count
        guard case .claimed(let title, _) = e.claimGoal(id: "M1") else { return XCTFail("claim failed") }
        XCTAssertEqual(title, "Get through your first week")
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.001)
        XCTAssertEqual(e.state.statement.count, statement)
        XCTAssertGreaterThan(e.state.credit, credit)
        XCTAssertEqual(e.claimGoal(id: "M1"), .notReady, "once only")
        XCTAssertTrue(e.claimableGoals.isEmpty)
    }

    func testLevelMathAndPersistence() throws {
        XCTAssertEqual(PlayerLevel.level(forXP: 0), 1)
        XCTAssertEqual(PlayerLevel.level(forXP: 49), 1)
        XCTAssertEqual(PlayerLevel.level(forXP: 50), 2)
        XCTAssertEqual(PlayerLevel.level(forXP: 150), 3)
        XCTAssertEqual(PlayerLevel.level(forXP: 500), 5)
        var e = try game()
        XCTAssertEqual(e.playerLevel.level, 1)
        e.update { s, _, _ in PlayerLevel.award(&s, 80) }
        let info = e.playerLevel
        XCTAssertEqual(info.level, 2)
        XCTAssertEqual(info.xpIntoLevel, 30)
        XCTAssertEqual(info.xpForNext, 100)
        XCTAssertEqual(info.progress, 0.3, accuracy: 1e-9)
        XCTAssertTrue(e.pendingCelebrations.contains { $0.title == "Level 2" })
        let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertEqual(PlayerLevel.info(back), info)
    }
}
