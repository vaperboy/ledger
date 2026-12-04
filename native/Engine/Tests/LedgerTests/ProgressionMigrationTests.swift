import XCTest
import GameCore
@testable import SaveSystem
@testable import Simulation

final class ProgressionMigrationTests: XCTestCase {
    private func oldSave() throws -> GameState {
        let url: URL = try XCTUnwrap(Bundle.module.url(forResource: "save_progression_old", withExtension: "json", subdirectory: "Golden"))
        return try SaveStore.read(data: Data(contentsOf: url)).0
    }

    func testAnOldSaveLoadsWithItsProgressKeptAndTheRetiredSystemsGone() throws {
        let s: GameState = try oldSave()
        for key in ["dy59", "playStreak", "pcnt", "car"] { XCTAssertNil(s.rest[key], key) }
        XCTAssertEqual(PlayerLevel.info(s).xp, 400 + (10 + 72) + (10 + 144), "finished monthly goals that were never claimed are paid as XP")
        XCTAssertEqual(PlayerRanks.goalOutfits(s), ["outfit.goal.regulars", "outfit.goal.coinvest"], "earned and claimable career outfits are kept")
        let msn: JSONValue = try XCTUnwrap(s.rest[PlayMissions.storeKey])
        XCTAssertTrue(msn["s"].isNull)
        XCTAssertEqual(msn["d"]["l"].array.map { $0["id"].string }, ["d.rev", "d.dec"], "unfinished counter goals go, finished ones stay claimable")
        XCTAssertEqual(msn["w"]["l"].array.map { $0["id"].string }, ["w.hire"])
        let miles: JSONValue = try XCTUnwrap(s.rest["miles"])
        XCTAssertTrue(miles["s"].isNull && miles["bs"].isNull)
        XCTAssertEqual(miles["bw"].double, 700)
        XCTAssertEqual(miles["r"].array.count, 1)
        let ladder: JSONValue = try XCTUnwrap(s.rest["ldr"])
        XCTAssertTrue(ladder["adv"].isNull)
        XCTAssertFalse(ladder["done"]["M1"].isNull)
    }

    func testTheMigrationRunsOnceAndChangesNothingTheSecondTime() throws {
        let once: [String: JSONValue] = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(try oldSave())).object
        XCTAssertEqual(once[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion)
        XCTAssertEqual(ProgressionMigration.retiredProgressionMigrated(once), once)
        XCTAssertEqual(NativeSaveFormat.upgrade(once, from: NativeSaveFormat.currentVersion), once)
    }

    func testKeptOutfitsAreWearableAndTheEngineReadsThem() throws {
        let s: GameState = try oldSave()
        let (data, events, marketing) = try GameEngine.loadResources()
        let e = GameEngine(state: s, data: data, events: events, marketing: marketing)
        XCTAssertEqual(e.goalOutfits.count, 2)
        for id in e.goalOutfits { XCTAssertNotNil(GoldCosmetics.cosmetic(id), id) }
        XCTAssertTrue(Set(e.goalOutfits).isSubset(of: CosmeticCatalog.earned(level: 1, bestRank: 0, goalRewards: e.goalOutfits)))
        XCTAssertFalse(CosmeticCatalog.earned(level: 1, bestRank: 0, goalRewards: []).contains("outfit.goal.coinvest"))
    }
}
