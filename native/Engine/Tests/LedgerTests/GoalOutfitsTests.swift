import XCTest
import GameCore
@testable import SaveSystem
@testable import Simulation

final class GoalOutfitsTests: XCTestCase {
    func testKeptOutfitsAreWearableAndTheEngineReadsThem() throws {
        var s: GameState = try ScenarioTests.engine("UK").state
        s.rest[GoalOutfits.goalOutfitsKey] = .array([.string("outfit.goal.regulars"), .string("outfit.goal.coinvest")])
        let (data, events, marketing) = try GameEngine.loadResources()
        let e = GameEngine(state: s, data: data, events: events, marketing: marketing)
        XCTAssertEqual(e.goalOutfits.count, 2)
        for id in e.goalOutfits { XCTAssertNotNil(GoldCosmetics.cosmetic(id), id) }
        XCTAssertTrue(Set(e.goalOutfits).isSubset(of: CosmeticCatalog.earned(level: 1, bestRank: 0, goalRewards: e.goalOutfits)))
        XCTAssertFalse(CosmeticCatalog.earned(level: 1, bestRank: 0, goalRewards: []).contains("outfit.goal.coinvest"))
    }
}
