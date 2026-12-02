import XCTest
import GameCore
@testable import Simulation

final class SeasonProgressTests: XCTestCase {
    private var start1: Int { SeasonCatalog.firstSeasonStart ?? 0 }
    private var start2: Int { start1 + SeasonPass.seasonDays }
    private var start3: Int { start2 + SeasonPass.seasonDays }

    override func tearDown() { TrustedClock.reset() }

    private func state() throws -> GameEngine { try GameEngine.newGame(countryCode: "NO", playerName: "T", seed: 3) }

    private func award(_ e: inout GameEngine, _ points: Int, day: Int) {
        e.update { s, _, _ in PlayerLevel.award(&s, points, today: day) }
    }

    func testOneXPRaisesTheLevelAndFillsTheTrack() throws {
        var e = try state()
        let before: PlayerLevel.Info = e.playerLevel
        award(&e, 500, day: start1 + 3)
        XCTAssertEqual(e.playerLevel.xp, before.xp + 500)
        var p = SeasonPass(today: start1 + 3)
        XCTAssertEqual(p.observe(PlayerLevel.profile(of: e.state), today: start1 + 3), 500)
        XCTAssertEqual(p.xp, 500)
        XCTAssertEqual(p.tier, 2)
        award(&e, 40, day: start1 + 3)
        p.observe(PlayerLevel.profile(of: e.state), today: start1 + 3)
        XCTAssertEqual(p.xp, 540)
        XCTAssertEqual(e.playerLevel.xp, before.xp + 540, "the level and the track read the same points")
    }

    func testANewSeasonStartsEveryoneAtTierZeroWhateverTheirLevel() throws {
        var e = try state()
        award(&e, PlayerLevel.threshold(60), day: start1 + 5)
        XCTAssertGreaterThanOrEqual(e.playerLevel.level, 60)
        var p = SeasonPass(today: start1 + 5)
        p.observe(PlayerLevel.profile(of: e.state), today: start1 + 5)
        XCTAssertEqual(p.tier, SeasonPass.tierCount, "XP earned inside the season is the season's own")
        p.observe(PlayerLevel.profile(of: e.state), today: start2)
        XCTAssertEqual(p.seasonNumber, 2)
        XCTAssertEqual(p.xp, 0)
        XCTAssertEqual(p.tier, 0)
        XCTAssertEqual(p.claimableCount(isPlus: true), 0)
        var fresh = SeasonPass(today: start2)
        fresh.observe(PlayerLevel.profile(of: e.state), today: start2 + 40)
        XCTAssertEqual(fresh.tier, 0, "a pass made later reads the same profile and still starts at zero")
    }

    func testALevelSixtyPlayerWithNoSeasonRecordNeverUnlocksATier() throws {
        var e = try state()
        e.update { s, _, _ in
            var v: JSONValue = s.rest["lvl"] ?? .object([:])
            v["xp"] = .number(Double(PlayerLevel.threshold(60)))
            s.rest["lvl"] = v
        }
        XCTAssertGreaterThanOrEqual(e.playerLevel.level, 60)
        XCTAssertNil(PlayerLevel.profile(of: e.state).seasonXP)
        var p = SeasonPass(today: start1 + 1)
        for d in [start1 + 1, start1 + 50, start2, start3 + 9] {
            p.observe(PlayerLevel.profile(of: e.state), today: d)
            XCTAssertEqual(p.tier, 0, "day \(d)")
            XCTAssertTrue(p.claimAll(isPlus: true, today: d).isEmpty)
            XCTAssertEqual(p.claimableCount(isPlus: true), 0)
        }
    }

    func testOnlyXPEarnedAfterTheSeasonStartsFillsIt() throws {
        var e = try state()
        award(&e, 900, day: start2 - 1)
        award(&e, 360, day: start2)
        var p = SeasonPass(today: start2)
        p.observe(PlayerLevel.profile(of: e.state), today: start2)
        XCTAssertEqual(p.xp, 360)
        XCTAssertEqual(p.tier, 2)
        XCTAssertEqual(PlayerLevel.seasonXP(e.state, season: 1), 900)
        XCTAssertEqual(PlayerLevel.seasonXP(e.state, season: 2), 360)
    }

    func testXPBeforeTheFirstSeasonCountsForNoSeason() throws {
        var e = try state()
        award(&e, 700, day: start1 - 1)
        XCTAssertNil(PlayerLevel.profile(of: e.state).seasonXP)
        XCTAssertEqual(e.playerLevel.xp, 700)
        var p = SeasonPass(today: start1)
        p.observe(PlayerLevel.profile(of: e.state), today: start1)
        XCTAssertEqual(p.xp, 0)
    }

    func testClaimingTwiceGivesOneReward() {
        var p = SeasonPass(today: start2)
        p.earned = SeasonPass.xpPerTier * 2
        guard case .claimed(let first) = p.claim(.free, tier: 2, isPlus: false, today: start2) else { return XCTFail("claims once") }
        XCTAssertEqual(first.kind, .xp)
        XCTAssertEqual(p.owedXP, first.amount)
        XCTAssertEqual(p.claim(.free, tier: 2, isPlus: false, today: start2), .alreadyClaimed)
        XCTAssertEqual(p.owedXP, first.amount, "the boost is owed once")
        let again: [SeasonReward] = p.claimAll(isPlus: false, today: start2)
        XCTAssertFalse(again.contains { $0.id == first.id })
        XCTAssertEqual(p.owedXP, first.amount)
        let owned: Set<String> = p.owned
        _ = p.claimAll(isPlus: false, today: start2)
        XCTAssertEqual(p.owned, owned)
        XCTAssertEqual(p.claimed.count, Set(p.claimed).count)
    }

    func testAnOwedBoostIsPaidOnceAndARefusedClaimTakesItBack() {
        var p = SeasonPass(today: start2)
        p.earned = SeasonPass.xpPerTier * 2
        _ = p.claim(.free, tier: 2, isPlus: false, today: start2)
        let owed: Int = p.owedXP
        XCTAssertGreaterThan(owed, 0)
        XCTAssertTrue(p.revoke(.free, tier: 2))
        XCTAssertEqual(p.owedXP, 0)
        XCTAssertFalse(p.isClaimed(.free, tier: 2))
        XCTAssertFalse(p.revoke(.free, tier: 2))
        _ = p.claim(.free, tier: 2, isPlus: false, today: start2)
        p.settle(xp: owed)
        XCTAssertEqual(p.owedXP, 0)
        p.settle(xp: owed)
        XCTAssertEqual(p.owedXP, 0)
    }

    func testTheSeasonChangesWhileTheAppIsOpen() throws {
        var e = try state()
        award(&e, 400, day: start2 - 1)
        var p = SeasonPass(today: start2 - 1)
        p.observe(PlayerLevel.profile(of: e.state), today: start2 - 1)
        _ = p.claimAll(isPlus: false, today: start2 - 1)
        let open: Int = p.unclaimedFree
        XCTAssertEqual(p.seasonNumber, 1)
        award(&e, 100, day: start2)
        p.observe(PlayerLevel.profile(of: e.state), today: start2)
        XCTAssertEqual(p.seasonNumber, 2)
        XCTAssertEqual(p.xp, 100, "XP earned after midnight belongs to the new season")
        XCTAssertTrue(p.claimed.isEmpty)
        XCTAssertEqual(p.missedFree, open)
    }

    func testTheSeasonChangesWhileOfflineAcrossSeveralSeasons() throws {
        var e = try state()
        award(&e, 2_000, day: start1 + 20)
        var p = SeasonPass(today: start1 + 20)
        p.observe(PlayerLevel.profile(of: e.state), today: start1 + 20)
        _ = p.claimAll(isPlus: false, today: start1 + 20)
        p.observe(PlayerLevel.profile(of: e.state), today: start3 + 4)
        XCTAssertEqual(p.seasonNumber, 3)
        XCTAssertEqual(p.xp, 0)
        XCTAssertTrue(p.claimed.isEmpty)
        XCTAssertEqual(p.claim(.free, tier: 1, isPlus: false, today: start3 + 4), .tierNotReached)
    }

    func testAReinstallKeepsClaimsFromTheServerAndAProfileKeepsItsSeasonXP() throws {
        var e = try state()
        award(&e, 900, day: start1 + 8)
        let profile: ProfileProgress = PlayerLevel.profile(of: e.state)
        var reinstalled = SeasonPass(today: start1 + 9)
        reinstalled.claimed = ["f1", "f3"]
        XCTAssertEqual(reinstalled.tier, 3, "claims restored from the server are never shown as unreached")
        XCTAssertEqual(reinstalled.claim(.free, tier: 1, isPlus: false, today: start1 + 9), .alreadyClaimed)
        reinstalled.observe(profile, today: start1 + 9)
        XCTAssertEqual(reinstalled.xp, 900)
        XCTAssertEqual(reinstalled.tier, 5)
        var other = try state()
        other.update { s, _, _ in PlayerLevel.adopt(&s, profile: profile) }
        XCTAssertEqual(PlayerLevel.seasonXP(other.state, season: 1), 900, "a new device gets the season's points with the profile")
        XCTAssertEqual(other.playerLevel.xp, profile.xp)
    }

    func testProfilesMergeSeasonXPByTheLargerRecord() {
        let a = ProfileProgress(xp: 100, seasonXP: ["1": 80, "2": 20])
        let b = ProfileProgress(xp: 300, seasonXP: ["1": 50, "2": 220])
        let m: ProfileProgress = a.merged(with: b, today: start2 + 1)
        XCTAssertEqual(m.xp, 300)
        XCTAssertEqual(m.seasonXP(1), 80)
        XCTAssertEqual(m.seasonXP(2), 220)
        XCTAssertEqual(a.merged(with: a, today: start2 + 1), a)
    }

    func testSeasonXPFromAFutureSeasonIsDroppedWhenTheClockIsCorrected() {
        let skewed = ProfileProgress(xp: 900, seasonXP: ["1": 10, "3": 500])
        let m: ProfileProgress = skewed.merged(with: ProfileProgress(), today: start2 + 1)
        XCTAssertEqual(m.seasonXP(1), 10)
        XCTAssertEqual(m.seasonXP(3), 0)
        XCTAssertEqual(m.xp, 900, "lifetime XP and level are untouched")
    }

    func testAClockMovedBackwardsNeitherRewindsNorReopensClaims() {
        var p = SeasonPass(today: start2 + 5)
        p.earned = SeasonPass.xpPerTier * 3
        guard case .claimed = p.claim(.free, tier: 1, isPlus: false, today: start2 + 5) else { return XCTFail("claims") }
        XCTAssertFalse(p.rollover(today: start1 + 5))
        XCTAssertEqual(p.seasonNumber, 2)
        XCTAssertTrue(p.isClaimed(.free, tier: 1))
        XCTAssertEqual(p.claim(.free, tier: 3, isPlus: false, today: start1 + 5), .seasonEnded)
        XCTAssertEqual(p.claim(.free, tier: 1, isPlus: false, today: start2 + 5), .alreadyClaimed)
    }

    func testTheServerCorrectsAClockThatRanAhead() {
        var p = SeasonPass(today: start1 + 5)
        p.earned = 300
        XCTAssertTrue(p.rollover(today: start2 + 2))
        XCTAssertEqual(p.seasonNumber, 2)
        XCTAssertTrue(p.follow(serverSeason: 1))
        XCTAssertEqual(p.seasonNumber, 1)
        XCTAssertFalse(p.follow(serverSeason: 1))
        XCTAssertNil(p.missedFree, "going back does not invent a missed note")
    }

    func testExpiredSeasonRewardsCannotBeClaimed() {
        var p = SeasonPass(today: start1 + 100)
        p.earned = SeasonPass.maxXP
        XCTAssertEqual(p.claim(.free, tier: 1, isPlus: true, today: start2), .seasonEnded)
        XCTAssertTrue(p.claimAll(isPlus: true, today: start2).isEmpty)
        XCTAssertTrue(p.claimed.isEmpty)
        XCTAssertTrue(p.owned.isEmpty)
        guard case .claimed = p.claim(.free, tier: 1, isPlus: true, today: start2 - 1) else { return XCTFail("the last day of the season still claims") }
    }

    func testPremiumBoughtMidSeasonOpensTheTiersAlreadyReached() {
        var p = SeasonPass(today: start1 + 60)
        p.earned = 10 * SeasonPass.xpPerTier
        _ = p.claimAll(isPlus: false, today: start1 + 60)
        XCTAssertTrue(p.claimed.allSatisfy { $0.hasPrefix("f") })
        XCTAssertEqual(p.claimableCount(isPlus: false), 0)
        let premiumReached: Int = (1...10).filter { p.reward(.premium, tier: $0) != nil }.count
        XCTAssertGreaterThan(premiumReached, 0)
        XCTAssertEqual(p.claimableCount(isPlus: true), premiumReached)
        let got: [SeasonReward] = p.claimAll(isPlus: true, today: start1 + 60)
        XCTAssertEqual(got.count, premiumReached)
        XCTAssertTrue(got.allSatisfy { $0.premium && $0.tier <= 10 })
        XCTAssertEqual(p.claim(.premium, tier: 11, isPlus: true, today: start1 + 60), .tierNotReached)
    }

    func testBoughtTiersDoNotRaiseTheLevelButXPDoes() throws {
        var e = try state()
        var p = SeasonPass(today: start1 + 2)
        p.buyTiers(3)
        p.observe(PlayerLevel.profile(of: e.state), today: start1 + 2)
        XCTAssertEqual(p.tier, 3)
        XCTAssertEqual(e.playerLevel.xp, 0)
        award(&e, 180, day: start1 + 2)
        p.observe(PlayerLevel.profile(of: e.state), today: start1 + 2)
        XCTAssertEqual(p.tier, 4)
    }

    func testSeasonDaysFollowTheServerDayInEveryTimeZone() {
        let zones: [String] = ["Pacific/Kiritimati", "America/Los_Angeles", "UTC", "Asia/Kolkata"]
        let epochDay: Int = SeasonCatalog.eraDay(year: 1970, month: 1, day: 1)
        let lastSecond: Double = Double(start2 - epochDay) * 86_400 - 1
        let previous: TimeZone = NSTimeZone.default
        defer { NSTimeZone.default = previous }
        for id in zones {
            guard let zone = TimeZone(identifier: id) else { continue }
            NSTimeZone.default = zone
            TrustedClock.reset()
            TrustedClock.sync(serverTime: lastSecond, uptime: 0)
            XCTAssertEqual(TrustedClock.utcDay(uptime: 0), start2 - 1, id)
            XCTAssertEqual(SeasonPass.seasonIndex(today: TrustedClock.utcDay(uptime: 0)), 0, id)
            TrustedClock.sync(serverTime: lastSecond + 1, uptime: 0)
            XCTAssertEqual(SeasonPass.seasonIndex(today: TrustedClock.utcDay(uptime: 0)), 1, id)
        }
    }

    func testTheEngineCountsAnsweredDecisionsAndDays() throws {
        var e = try GameEngine.newGame(countryCode: "NO", playerName: "T", seed: 3)
        let before: Int = MissionCounters.counters(e.state)["advance"] ?? 0
        _ = e.nextDay()
        XCTAssertEqual(MissionCounters.counters(e.state)["advance"], before + 1)
        e.update { s, _, _ in MissionCounters.noteAnswer(&s, decision: true); MissionCounters.noteAnswer(&s, decision: false) }
        let c: [String: Int] = MissionCounters.counters(e.state)
        XCTAssertEqual(c["decision"], 1)
        XCTAssertEqual(c["event"], 1)
        XCTAssertEqual(c["answered"], 2)
    }
}
