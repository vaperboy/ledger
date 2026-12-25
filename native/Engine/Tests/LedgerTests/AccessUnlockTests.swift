import XCTest
import GameCore
@testable import Businesses
@testable import Simulation

final class AccessUnlockTests: XCTestCase {
    private func engine(level: Int) throws -> GameEngine {
        var e: GameEngine = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5, story: .fresh, tradeID: "cafe")
        e.update { s, _, _ in
            var v: JSONValue = s.rest["lvl"] ?? .object([:])
            v["xp"] = .number(Double(PlayerLevel.threshold(level)))
            s.rest["lvl"] = v
        }
        return e
    }

    func testANewCompanyOpensAtLevelFiveBeforeGroupAtSeven() throws {
        XCTAssertLessThan(FeatureUnlocks.unlockLevel(.newCompany), FeatureUnlocks.unlockLevel(.group))
        let nine: GameEngine = try engine(level: 4)
        XCTAssertTrue(nine.state.companies.contains { $0.status.isLive })
        XCTAssertFalse(FeatureUnlocks.canStartCompany(nine.state))
        let ten: GameEngine = try engine(level: 5)
        XCTAssertTrue(FeatureUnlocks.canStartCompany(ten.state))
        XCTAssertFalse(FeatureUnlocks.isUnlocked(.group, ten.state))
        XCTAssertEqual(FeatureUnlocks.visibility(.chain, ten.state), .locked("Unlocks at level 6"))
    }

    func testTheLauncherShowsEveryLockedFeatureWithItsLevel() throws {
        let e: GameEngine = try engine(level: 5)
        XCTAssertEqual(FeatureUnlocks.visibility(.franchise, e.state), .hidden)
        XCTAssertEqual(FeatureUnlocks.launcherVisibility(.franchise, e.state), .locked("Unlocks at level 18"))
        XCTAssertEqual(FeatureUnlocks.launcherVisibility(.marketing, e.state), .open)
        let p: LevelGates.Progress = LevelGates.progress(.franchise, e.state)
        XCTAssertGreaterThan(p.fraction, 0)
        XCTAssertLessThan(p.fraction, 1)
    }

    func testAdminPowersNeverMakeAFounder() {
        let now: Date = Date()
        let admin: EntitlementSnapshot = EntitlementSnapshot.free.withAdminPowers()
        XCTAssertTrue(admin.isPro(now: now))
        XCTAssertTrue(admin.isPlus(now: now))
        XCTAssertFalse(admin.isFounder())
        XCTAssertFalse(PlanPerks.showsFounderSeal(purchased: EntitlementSnapshot(owned: [.pro, .proYearly])))
        XCTAssertTrue(PlanPerks.showsFounderSeal(purchased: EntitlementSnapshot(owned: [.founder])))
    }

    func testProDoesNotIncludeTheSeasonPremiumTrack() {
        XCTAssertTrue(PlanPerks.premiumUnlockLine(season: 3, ownsPro: true).hasSuffix("You have Plus for life, so it is open."))
        XCTAssertEqual(PlanPerks.premiumUnlockLine(season: 3, ownsPro: false), "The premium track opens with Magnate Plus, Plus for life or a premium pass for Season 3.")
        XCTAssertEqual(PlanPerks.premiumUnlockLine(season: 1, ownsPro: false), "The premium track opens with Magnate Plus, Plus for life, a premium pass for Season 1 or the Founder's Edition.")
    }
}
