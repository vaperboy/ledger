import XCTest
import GameCore
@testable import Simulation

final class SeasonPassTests: XCTestCase {

    override func setUp() { SeasonStartForTests.runningNow() }
    override func tearDown() { SeasonStartForTests.usual() }
    private var start1: Int { SeasonCatalog.firstSeasonStart ?? 0 }
    private var start2: Int { start1 + SeasonPass.seasonDays }
    private var start3: Int { start2 + SeasonPass.seasonDays }
    private var day: Int { start1 + 10 }

    func testTierMath() {
        XCTAssertEqual(SeasonPass.tier(forXP: 0), 0)
        XCTAssertEqual(SeasonPass.tier(forXP: 69), 0)
        XCTAssertEqual(SeasonPass.tier(forXP: 70), 1)
        XCTAssertEqual(SeasonPass.tier(forXP: 3_499), 49)
        XCTAssertEqual(SeasonPass.tier(forXP: 3_500), 50)
        XCTAssertEqual(SeasonPass.tier(forXP: 99_999), 50)
        var p = SeasonPass(today: day)
        p.earned = 130
        XCTAssertEqual(p.tier, 1)
        XCTAssertEqual(p.xpIntoTier, 60)
        XCTAssertEqual(p.progressText, "Tier 1 of 50. 60 of 70 XP to tier 2")
        p.earned = 3_500
        XCTAssertTrue(p.isComplete)
        XCTAssertEqual(p.tierProgress, 1)
    }

    func testBoughtTiersAddToProgressAndStopAtTheTop() {
        var p = SeasonPass(today: day)
        XCTAssertEqual(p.buyTiers(10), 10)
        XCTAssertEqual(p.xp, 10 * SeasonPass.xpPerTier)
        XCTAssertEqual(p.buyTiers(100), 40)
        XCTAssertTrue(p.isComplete)
        XCTAssertEqual(p.buyTiers(5), 0)
        XCTAssertEqual(p.buyTiers(-3), 0)
        p.earned = 5_000
        XCTAssertEqual(p.xp, SeasonPass.maxXP, "the track never counts past the top")
    }

    func testBoughtTiersFollowTheServerAndResetEachSeason() {
        var p = SeasonPass(today: day)
        p.buyTiers(4)
        p.matchBoughtTiers(server: 2, replace: false)
        XCTAssertEqual(p.boughtTiers, 4)
        p.matchBoughtTiers(server: 2, replace: true)
        XCTAssertEqual(p.boughtTiers, 2)
        p.matchBoughtTiers(server: 900, replace: false)
        XCTAssertEqual(p.boughtTiers, SeasonPass.tierCount)
        XCTAssertTrue(p.rollover(today: start2))
        XCTAssertEqual(p.boughtTiers, 0)
    }

    func testClaimingRules() {
        var p = SeasonPass(today: day)
        XCTAssertEqual(p.claim(.free, tier: 1, isPlus: false, today: day), .tierNotReached)
        p.earned = SeasonPass.xpPerTier * 3
        guard case .claimed(let r) = p.claim(.free, tier: 1, isPlus: false, today: day) else { return XCTFail("free tier 1 should claim") }
        XCTAssertEqual(r.id, "outfit.s1.pennant")
        XCTAssertEqual(p.claim(.free, tier: 1, isPlus: false, today: day), .alreadyClaimed)
        XCTAssertEqual(p.claim(.free, tier: 2, isPlus: false, today: day), .noReward)
        XCTAssertEqual(p.claim(.premium, tier: 1, isPlus: false, today: day), .needsPlus, "Pro-once and free players get the free track only")
        XCTAssertFalse(p.canClaim(.premium, tier: 1, isPlus: false))
        XCTAssertTrue(p.canClaim(.premium, tier: 1, isPlus: true))
        guard case .claimed = p.claim(.premium, tier: 1, isPlus: true, today: day) else { return XCTFail("premium should claim with Plus") }
        XCTAssertTrue(p.owned.contains("outfit.s1.moss"))
        XCTAssertNil(p.equipped["outfit"], "an outfit is collected and worn from the avatar editor, not equipped here")
        XCTAssertEqual(p.claimableCount(isPlus: true), 3)
        XCTAssertEqual(p.claimableCount(isPlus: false), 1)
        XCTAssertEqual(p.claimAll(isPlus: false, today: day).map(\.id), ["backdrop.ledger"])
        XCTAssertEqual(p.claimAll(isPlus: true, today: day).map(\.id), ["outfit.s1.walnut", "advisor.patience"])
    }

    func testRewardsAreCosmeticOrComfortAndUnique() {
        let ids = SeasonRewards.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(SeasonRewards.all.allSatisfy { (1...SeasonPass.tierCount).contains($0.tier) })
        var seen = Set<String>()
        for r in SeasonRewards.all { XCTAssertTrue(seen.insert("\(r.season)\(r.premium)\(r.tier)").inserted, "one reward per tier and track") }
        XCTAssertNotNil(SeasonRewards.reward(.free, tier: 30))
        XCTAssertNotNil(SeasonRewards.reward(.premium, tier: 30))
    }

    func testFreeTrackRewardsAreRarerThanPremium() {
        for season in 1...SeasonCatalog.all.count {
            let when: Int = SeasonCatalog.startDay(of: season) ?? SeasonCatalog.today()
            let free: [Int] = (1...SeasonPass.tierCount).filter { SeasonRewards.reward(.free, tier: $0, season: season, today: when) != nil }
            let premium: [Int] = (1...SeasonPass.tierCount).filter { SeasonRewards.reward(.premium, tier: $0, season: season, today: when) != nil }
            XCTAssertLessThanOrEqual(free.count, 16, "free every three or four tiers")
            XCTAssertGreaterThanOrEqual(premium.count, 48, "premium nearly every tier")
            for (a, b) in zip(free, free.dropFirst()) { XCTAssertLessThanOrEqual(b - a, 5, "season \(season) free gap \(a) to \(b)") }
        }
    }

    func testEquip() {
        var p = SeasonPass(today: day)
        p.earned = SeasonPass.maxXP
        _ = p.claimAll(isPlus: true, today: day)
        p.equip("backdrop.marble")
        XCTAssertEqual(p.equipped["backdrop"], "backdrop.marble")
        p.equip("outfit.s1.pennant")
        XCTAssertNil(p.equipped["outfit"], "an outfit is collected, then worn from the avatar editor")
        var q = SeasonPass(today: day)
        q.equip("backdrop.marble")
        XCTAssertNil(q.equipped["backdrop"], "an unowned reward cannot be equipped")
    }

    func testSeasonRollover() {
        var p = SeasonPass(today: day)
        p.earned = 300
        _ = p.claimAll(isPlus: true, today: day)
        let owned = p.owned
        XCTAssertFalse(p.rollover(today: start2 - 1))
        XCTAssertEqual(p.daysLeft(today: start2 - 1), 1)
        XCTAssertTrue(p.rollover(today: start2))
        XCTAssertEqual(p.seasonNumber, 2)
        XCTAssertEqual(p.xp, 0)
        XCTAssertTrue(p.claimed.isEmpty)
        XCTAssertEqual(p.owned, owned, "owned cosmetics survive the rollover")
        XCTAssertEqual(p.startDay, start2)
        XCTAssertTrue(p.rollover(today: start1 + SeasonPass.seasonDays * 4 + 3))
        XCTAssertEqual(p.seasonNumber, 5)
    }

    func testTheLastDaysWarnAboutRewardsThatWouldBeLost() {
        var p = SeasonPass(today: day)
        XCTAssertNil(p.endingNote(today: day, isPlus: false), "no warning early in the season")
        p.earned = 4 * SeasonPass.xpPerTier
        let late = start2 - 3
        let waiting = p.endingNote(today: late, isPlus: false)
        XCTAssertTrue(waiting?.contains("waiting") == true && waiting?.contains("added to your account") == true, waiting ?? "")
        _ = p.claimAll(isPlus: false, today: late)
        let close = p.endingNote(today: late, isPlus: false)
        XCTAssertTrue(close?.contains("tier 4") == true && close?.contains("points away") == true, close ?? "")
        XCTAssertEqual(p.xpToNextTier, SeasonPass.xpPerTier)
        p.earned = SeasonPass.maxXP
        _ = p.claimAll(isPlus: true, today: late)
        XCTAssertNil(p.endingNote(today: late, isPlus: true), "a finished pass has nothing to warn about")
    }

    func testTheSeasonEndGrantsEveryEarnedRewardThatWasNotClaimed() {
        var p = SeasonPass(today: day)
        p.earned = 5 * SeasonPass.xpPerTier
        guard case .claimed = p.claim(.free, tier: 1, isPlus: false, today: day) else { return XCTFail("tier 1 claims") }
        let earned: [String] = p.earnedUnclaimed
        XCTAssertFalse(earned.contains("f1"))
        XCTAssertTrue(earned.contains("f3"))
        XCTAssertTrue(earned.allSatisfy { (k: String) -> Bool in (Int(k.dropFirst()) ?? 99) <= 5 })
        XCTAssertTrue(p.rollover(today: start2))
        XCTAssertEqual(p.settlement, SeasonSettlement(season: 1, keys: earned))
        var premium = p
        let free: [SeasonPass.SettledReward] = p.takeSettlement(premium: false, today: start2)
        XCTAssertEqual(free.map { $0.track.rawValue + String($0.tier) }, earned.filter { $0.hasPrefix("f") })
        XCTAssertTrue(free.allSatisfy { p.owned.contains($0.reward.id) })
        XCTAssertNil(p.settlement)
        XCTAssertTrue(p.takeSettlement(premium: false, today: start2).isEmpty, "granted once")
        XCTAssertTrue(SeasonPass.settledNote(free)?.contains("now in your account") == true)
        XCTAssertNil(SeasonPass.settledNote([]))
        XCTAssertEqual(premium.takeSettlement(premium: true, today: start2).count, earned.count)
    }

    func testCodableRoundTrip() throws {
        var p = SeasonPass(today: day)
        p.earned = 700; p.boughtTiers = 2; p.owedXP = 60; p.claimed = ["f1"]; p.owned = ["outfit.s1.pennant"]
        let back = try JSONDecoder().decode(SeasonPass.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(back, p)
    }

    func testAnOldSaveKeepsItsSeasonProgressAsCarriedXP() throws {
        let old = Data(#"{"firstDay":5,"season":0,"xp":1000,"claimed":["f1"],"owned":["outfit.s1.pennant"],"equipped":{},"xpDay":5,"xpToday":0,"cashStreak":0,"loginDay":4}"#.utf8)
        var p: SeasonPass = try JSONDecoder().decode(SeasonPass.self, from: old)
        XCTAssertEqual(p.carried, 1000)
        XCTAssertEqual(p.tier, 14)
        XCTAssertEqual(p.claimed, ["f1"])
        let back: SeasonPass = try JSONDecoder().decode(SeasonPass.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(back, p)
        XCTAssertEqual(back.carried, 1000, "the carried amount is not counted twice after a reload")
        XCTAssertTrue(p.rollover(today: start2))
        XCTAssertEqual(p.tier, 0, "carried progress ends with its season")
    }

    func testClaimingAllThenTheSeasonEndPaysNothingTwice() {
        var p = SeasonPass(today: day)
        p.earned = 6 * SeasonPass.xpPerTier
        let got = p.claimAll(isPlus: true, today: day)
        XCTAssertFalse(got.isEmpty)
        XCTAssertTrue(p.claimAll(isPlus: true, today: day).isEmpty)
        XCTAssertTrue(p.rollover(today: start2))
        XCTAssertTrue(p.takeSettlement(premium: true, today: start2).isEmpty)
    }

    func testThePassRewardsThatOpenCountOnlyDrawnOnesNotYetClaimed() {
        var p = SeasonPass(today: day)
        p.earned = 14 * SeasonPass.xpPerTier
        let drawn = (1...14).filter { t in p.reward(.premium, tier: t, today: day).map { GoldCosmetics.isDrawn($0.id) } == true }.count
        XCTAssertEqual(p.passRewardsOpening(), drawn)
        var boosted = p
        boosted.buyTiers(10)
        XCTAssertEqual(boosted.tier, 24)
        XCTAssertGreaterThan(boosted.passRewardsOpening(), drawn)
        _ = p.claimAll(isPlus: true, today: day)
        XCTAssertEqual(p.passRewardsOpening(), 0)
    }
}
