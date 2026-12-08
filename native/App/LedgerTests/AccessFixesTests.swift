import XCTest
import GameCore
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class AccessFixesTests: XCTestCase {
    private func engine(level: Int) throws -> GameEngine {
        var e: GameEngine = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 5, story: .fresh, tradeID: "cafe")
        e.update { s, _, _ in
            var v: JSONValue = s.rest["lvl"] ?? .object([:])
            v["xp"] = .number(Double(PlayerLevel.threshold(level)))
            s.rest["lvl"] = v
        }
        return e
    }

    private func profile(_ name: String) -> PlayerProfile {
        PlayerProfile(id: "me", code: "ABC1234", displayName: name, avatarColour: 0, countryCode: "NO", level: 10, badges: [],
                      privacy: .everyone, companyCount: 1, companies: nil, gameWeek: 3, tradesCompleted: 0, relation: .you)
    }

    func testTheOwnServerNameNeverReadsTaken() {
        let me: PlayerProfile = profile("Matas")
        XCTAssertTrue(ProfileRules.isOwnName("Matas", profile: me))
        XCTAssertTrue(ProfileRules.isOwnName(" matas ", profile: me))
        XCTAssertFalse(ProfileRules.isOwnName("Odd", profile: me))
        XCTAssertFalse(ProfileRules.isOwnName("Matas", profile: nil))
        XCTAssertFalse(ProfileRules.showsTaken(.taken, name: "MATAS", profile: me, chosen: true))
        XCTAssertFalse(ProfileRules.showsTaken(.ok, name: "Odd", profile: me, chosen: true))
        XCTAssertFalse(ProfileRules.showsTaken(nil, name: "Odd", profile: me, chosen: true))
        XCTAssertFalse(ProfileRules.showsTaken(.taken, name: "Odd", profile: me, chosen: false))
        XCTAssertTrue(ProfileRules.showsTaken(.taken, name: "Odd", profile: me, chosen: true))
    }

    func testAdminPowersGiveProAndPlusButNeverTheFounderSeal() {
        let now: Date = Date()
        let admin: EntitlementSnapshot = EntitlementSnapshot.free.withAdminPowers()
        XCTAssertTrue(admin.isPro(now: now))
        XCTAssertTrue(admin.isPlus(now: now))
        XCTAssertFalse(admin.isFounder())
        XCTAssertFalse(PlanPerks.showsFounderSeal(purchased: EntitlementSnapshot.free))
        XCTAssertFalse(PlanPerks.showsFounderSeal(purchased: EntitlementSnapshot(owned: [.pro])))
        XCTAssertTrue(PlanPerks.showsFounderSeal(purchased: EntitlementSnapshot(owned: [.founder])))
        XCTAssertTrue(EntitlementSnapshot(owned: [.founder]).withAdminPowers().isFounder())
    }

    func testAtLevelTenANewCompanyStartsWhileGroupStaysLocked() throws {
        let e: GameEngine = try engine(level: 10)
        XCTAssertFalse(LevelGates.isOpen(.group, e.state))
        XCTAssertTrue(FeatureUnlocks.canStartCompany(e.state))
        XCTAssertEqual(LevelGates.visibility(.group, e.state), .locked("Unlocks at level 11"))
        let earlier: GameEngine = try engine(level: 9)
        XCTAssertTrue(earlier.state.companies.contains { (c: Company) -> Bool in c.status.isLive })
        XCTAssertFalse(FeatureUnlocks.canStartCompany(earlier.state))
    }

    func testEveryLevelGatedPhoneAppShowsLockedWithItsLevelInsteadOfHiding() throws {
        let e: GameEngine = try engine(level: 5)
        for app in PhoneApp.launcher where app != .admin {
            let state: GateVisibility = app.launcherState(e)
            XCTAssertNotEqual(state, .hidden, app.rawValue)
            XCTAssertEqual(state == .open, app.isOpen(e), app.rawValue)
            if let f = app.launcherFeature, !LevelGates.isOpen(f, e.state) {
                XCTAssertEqual(state, .locked("Unlocks at level \(LevelGates.level(f))"), app.rawValue)
            }
        }
        XCTAssertEqual(PhoneApp.startups.launcherFeature, .ventures)
        XCTAssertEqual(PhoneApp.startups.launcherState(e), .locked("Unlocks at level 21"))
        let summary: PhoneHomeSummary = PhoneHomeSummary.make(e)
        let p: Double = try XCTUnwrap(summary.progress[.startups])
        XCTAssertGreaterThan(p, 0)
        XCTAssertLessThan(p, 1)
        let open: GameEngine = try engine(level: 21)
        XCTAssertEqual(PhoneApp.startups.launcherState(open), .open)
    }

    func testThePassScreenSaysWhatOpensPremiumAndThatProDoesNot() {
        let line: String = PlanPerks.premiumUnlockLine(season: 2, ownsPro: true)
        XCTAssertTrue(line.contains("Ledger Plus"))
        XCTAssertTrue(line.contains("Season 2"))
        XCTAssertTrue(line.contains("Ledger Pro does not include it"))
        XCTAssertFalse(line.contains("Founder"))
        XCTAssertTrue(PlanPerks.premiumUnlockLine(season: 1, ownsPro: false).contains("Founder's Edition"))
        XCTAssertFalse(PlanPerks.premiumUnlockLine(season: 1, ownsPro: false).contains("Pro does not"))
    }
}
