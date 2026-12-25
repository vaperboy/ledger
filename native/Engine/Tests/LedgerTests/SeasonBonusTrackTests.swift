import XCTest
import GameCore
@testable import Simulation

final class SeasonBonusTrackTests: XCTestCase {

    override func setUp() { SeasonStartForTests.runningNow() }
    override func tearDown() { SeasonStartForTests.usual() }
    private var day: Int { (SeasonCatalog.firstSeasonStart ?? 0) + 10 }
    private var step: Int { SeasonBonusTrack.xpPerStep }

    func testTheTrackStaysShutUntilTheLastTier() {
        var p = SeasonPass(today: day)
        p.earned = SeasonPass.maxXP - 1
        XCTAssertFalse(p.isComplete)
        XCTAssertEqual(p.bonusXP, 0)
        XCTAssertEqual(p.bonusReady, 0)
        XCTAssertNil(p.claimBonus(premium: true, today: day))
        p.earned = SeasonPass.maxXP + step - 1
        XCTAssertEqual(p.bonusReady, 0)
        XCTAssertEqual(p.bonusIntoStep, step - 1)
    }

    func testEveryStepPaysAndEveryThirdIsABox() throws {
        var p = SeasonPass(today: day)
        p.earned = SeasonPass.maxXP + 4 * step + 10
        XCTAssertEqual(p.bonusReached, 4)
        XCTAssertEqual(p.bonusReady, 4)
        XCTAssertEqual(p.bonusIntoStep, 10)
        let free: SeasonBonusTrack.Prize = SeasonBonusTrack.rate(premium: false)
        let got: SeasonBonusTrack.Prize = try XCTUnwrap(p.claimBonus(premium: false, today: day))
        XCTAssertEqual(got, SeasonBonusTrack.Prize(gold: 3 * free.gold, boxes: free.boxes))
        XCTAssertEqual(p.bonusReady, 0)
        XCTAssertNil(p.claimBonus(premium: false, today: day), "nothing is paid twice")
        p.earned += 2 * step
        XCTAssertEqual(p.claimBonus(premium: false, today: day), SeasonBonusTrack.Prize(gold: free.gold, boxes: free.boxes))
    }

    func testPremiumIsSlightlyBetter() {
        let free: SeasonBonusTrack.Prize = SeasonBonusTrack.rate(premium: false)
        let premium: SeasonBonusTrack.Prize = SeasonBonusTrack.rate(premium: true)
        XCTAssertGreaterThan(free.gold, 0)
        XCTAssertGreaterThan(free.boxes, 0)
        XCTAssertGreaterThan(premium.gold, free.gold)
        XCTAssertGreaterThanOrEqual(premium.boxes, free.boxes)
        XCTAssertLessThanOrEqual(premium.gold, free.gold * 2)
    }

    func testObserveCountsXPPastTheTopAndBoughtTiersOpenTheTrack() {
        var p = SeasonPass(today: day)
        let profile = ProfileProgress(xp: 0, seasonXP: [String(p.seasonNumber): SeasonPass.maxXP + 2 * step])
        p.observe(profile, today: day)
        XCTAssertEqual(p.xp, SeasonPass.maxXP)
        XCTAssertEqual(p.reportedXP, SeasonPass.maxXP)
        XCTAssertEqual(p.reportedTotalXP, SeasonPass.maxXP + 2 * step)
        XCTAssertEqual(p.bonusReady, 2)
        var q = SeasonPass(today: day)
        q.buyTiers(SeasonPass.tierCount)
        q.earned = step
        XCTAssertEqual(q.bonusReady, 1)
    }

    func testServerClaimsFollowAndANewSeasonStartsAfresh() {
        var p = SeasonPass(today: day)
        p.earned = SeasonPass.maxXP + 5 * step
        p.matchBonusClaimed(server: 3, replace: false)
        XCTAssertEqual(p.bonusReady, 2)
        p.matchBonusClaimed(server: 1, replace: false)
        XCTAssertEqual(p.bonusClaimedSteps, 3)
        p.matchBonusClaimed(server: 1, replace: true)
        XCTAssertEqual(p.bonusClaimedSteps, 1)
        XCTAssertTrue(p.rollover(today: day + SeasonPass.seasonDays))
        XCTAssertEqual(p.bonusClaimedSteps, 0)
        XCTAssertEqual(p.bonusXP, 0)
        XCTAssertNil(p.claimBonus(premium: false, today: day), "an ended season pays nothing")
    }

    func testOldSavesDecodeWithoutBonusClaims() throws {
        let p = SeasonPass(today: day)
        var json = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as? [String: Any])
        json["bonusClaimed"] = nil
        let back = try JSONDecoder().decode(SeasonPass.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(back.bonusClaimedSteps, 0)
    }
}
