import XCTest
import GameCore
@testable import Simulation

final class AccountRewardsTests: XCTestCase {
    override func setUp() { SeasonStartForTests.runningNow() }
    override func tearDown() { SeasonStartForTests.usual() }

    private func newEngine() throws -> GameEngine { try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 3) }

    private func firstReward(_ kind: SeasonReward.Kind, track: SeasonPass.Track) -> (tier: Int, reward: SeasonReward)? {
        for t in 1...SeasonPass.tierCount {
            if let r = SeasonRewards.reward(track, tier: t, season: 1), r.kind == kind, r.amount > 0 { return (t, r) }
        }
        return nil
    }

    func testALoginDayIsPaidOnceAndAtTheStreakRate() throws {
        var e = try newEngine()
        let first = e.pay(.loginDay(today: 500, streakDay: 7))
        let again = e.pay(.loginDay(today: 500, streakDay: 7))
        let expected = LoginStreakRules.reward(day: 7)
        XCTAssertEqual(first, RewardGrant(xp: 0, gold: expected.gold, boxes: expected.boxes))
        XCTAssertEqual(first?.boxes, 1)
        XCTAssertNil(again)
        XCTAssertNotNil(e.pay(.loginDay(today: 501, streakDay: 8)))
    }

    func testTheLoginLedgerKeepsOnlyTheLatestDays() throws {
        var e = try newEngine()
        for d in 0..<30 { e.pay(.loginDay(today: d, streakDay: d + 1)) }
        XCTAssertEqual(e.state.rest["paid"]?["streak"].array.count, 2)
    }

    func testARaceWeekIsPaidOnce() throws {
        var e = try newEngine()
        XCTAssertEqual(e.pay(.raceWeek(week: 12, gold: 3)), RewardGrant(xp: 0, gold: 3))
        XCTAssertNil(e.pay(.raceWeek(week: 12, gold: 3)))
        XCTAssertNil(e.pay(.raceWeek(week: 13, gold: 0)))
        XCTAssertNotNil(e.pay(.raceWeek(week: 13, gold: 2)))
    }

    func testASeasonGoldTierIsPaidOnce() throws {
        guard let hit = firstReward(.gold, track: .free) else { return XCTFail("no gold tier") }
        var e = try newEngine()
        let first = e.pay(.seasonTier(season: 1, track: .free, tier: hit.tier, reward: hit.reward))
        let again = e.pay(.seasonTier(season: 1, track: .free, tier: hit.tier, reward: hit.reward))
        XCTAssertEqual(first, RewardGrant(xp: 0, gold: hit.reward.amount))
        XCTAssertNil(again)
        XCTAssertNotNil(e.pay(.seasonTier(season: 2, track: .free, tier: hit.tier, reward: hit.reward)))
    }

    func testASeasonBoxTierPaysBoxesOnceAndTracksAreSeparate() throws {
        guard let hit = firstReward(.box, track: .free) else { return XCTFail("no box tier") }
        var e = try newEngine()
        let first = e.pay(.seasonTier(season: 1, track: .free, tier: hit.tier, reward: hit.reward))
        XCTAssertEqual(first, RewardGrant(xp: 0, gold: 0, boxes: hit.reward.amount))
        XCTAssertNil(e.pay(.seasonTier(season: 1, track: .free, tier: hit.tier, reward: hit.reward)))
        XCTAssertNotNil(e.pay(.seasonTier(season: 1, track: .premium, tier: hit.tier, reward: hit.reward)))
    }

    func testASeasonRewardThatIsNeitherGoldNorBoxPaysNothing() throws {
        var e = try newEngine()
        let badge = SeasonReward(id: "x", tier: 1, premium: false, kind: .badge, title: "Badge", detail: "")
        XCTAssertNil(e.pay(.seasonTier(season: 1, track: .free, tier: 1, reward: badge)))
    }

    func testBonusStepsPayOncePerStepEvenWhenSpansOverlap() throws {
        var e = try newEngine()
        let span = SeasonBonusTrack.prize(after: 0, through: 5, premium: false)
        let first = e.pay(.seasonBonus(season: 1, after: 0, through: 5, premium: false))
        XCTAssertEqual(first, RewardGrant(xp: 0, gold: span.gold, boxes: span.boxes))
        XCTAssertNil(e.pay(.seasonBonus(season: 1, after: 0, through: 5, premium: false)))
        let more = SeasonBonusTrack.prize(after: 5, through: 7, premium: false)
        XCTAssertEqual(e.pay(.seasonBonus(season: 1, after: 3, through: 7, premium: false)), RewardGrant(xp: 0, gold: more.gold, boxes: more.boxes))
    }

    func testAccountRewardsSurviveASaveAndStayPaid() throws {
        var e = try newEngine()
        e.pay(.loginDay(today: 900, streakDay: 3))
        e.pay(.raceWeek(week: 40, gold: 1))
        let saved: Data = try JSONEncoder().encode(e.state)
        var again: GameEngine = e
        again.update { s, _, _ in s = (try? JSONDecoder().decode(GameState.self, from: saved)) ?? s }
        XCTAssertNil(again.pay(.loginDay(today: 900, streakDay: 3)))
        XCTAssertNil(again.pay(.raceWeek(week: 40, gold: 1)))
    }
}
