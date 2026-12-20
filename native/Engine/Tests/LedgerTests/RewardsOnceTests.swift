import XCTest
import GameCore
@testable import Events
@testable import Simulation

final class RewardsOnceTests: XCTestCase {
    private func xp(_ e: GameEngine) -> Int { PlayerLevel.info(e.state).xp }

    func testARewardWithTheSameKeyIsPaidOnce() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 3)
        let before = xp(e)
        var first: RewardGrant?
        var second: RewardGrant?
        e.update { s, _, _ in
            first = Rewards.grant(&s, source: .ladder, key: "M1", xp: 60, gold: 4)
            second = Rewards.grant(&s, source: .ladder, key: "M1", xp: 60, gold: 4)
        }
        XCTAssertEqual(first, RewardGrant(xp: 60, gold: 4))
        XCTAssertNil(second)
        XCTAssertEqual(xp(e), before + 60)
    }

    func testTheSameKeyUnderAnotherSourceIsAnotherReward() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 3)
        var a: RewardGrant?
        var b: RewardGrant?
        e.update { s, _, _ in
            a = Rewards.grant(&s, source: .ladder, key: "x", xp: 10)
            b = Rewards.grant(&s, source: .mission, key: "x", xp: 10)
        }
        XCTAssertNotNil(a)
        XCTAssertNotNil(b)
    }

    func testPlayAndWeekRewardsKeepOnlyTheLatestKeysSoTheLedgerStaysSmall() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 3)
        e.update { s, _, _ in for d in 0..<40 { Rewards.grant(&s, source: .day, key: "1|\(d)", xp: 1) } }
        XCTAssertEqual(e.state.rest["paid"]?["day"].array.count, 2)
    }

    func testAMissionClaimedTwiceAddsXPOnce() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 3)
        e.update { s, _, _ in
            s.rest[PlayMissions.storeKey] = .object([PlayMissions.Period.day.storeKey: .object(["i": .number(7), "k": .array([]),
                "l": .array([.object(["id": .string("m1"), "t": .string("easy"), "n": .number(1), "x": .number(1), "ti": .string("Test"), "c": .number(0)])])])])
        }
        let before = xp(e)
        let first = e.claimMission(.day, id: "m1")
        let again = e.claimMission(.day, id: "m1")
        guard case .claimed(_, let gained, _) = first else { return XCTFail("claim") }
        XCTAssertEqual(again, .notReady)
        XCTAssertEqual(xp(e), before + gained)
    }

    func testTrophyGoldIsHandedOutOnce() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 3)
        var paid: [Bool] = []
        e.update { s, _, _ in paid = [RewardLedger.claim(&s, source: .trophy, key: "million"), RewardLedger.claim(&s, source: .trophy, key: "million")] }
        XCTAssertEqual(paid, [true, false])
    }

    func testTheLadderIsCheckedOnceWhenTheWeekCloses() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 3)
        e.update { s, _, _ in PlayerGoals.startLadder(&s); s.day = 6 }
        let before = e.state.transient.ladderSweeps
        let outcome = e.nextDay()
        XCTAssertTrue(outcome.completedWeek)
        XCTAssertEqual(e.state.transient.ladderSweeps - before, 1)
        let mid = e.state.transient.ladderSweeps
        e.nextDay()
        XCTAssertEqual(e.state.transient.ladderSweeps - mid, 1)
    }
}
