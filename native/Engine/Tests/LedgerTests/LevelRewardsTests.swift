import XCTest
import GameCore
import Businesses
@testable import Simulation

final class LevelRewardsTests: XCTestCase {

    override func setUp() { SeasonStartForTests.runningNow() }
    override func tearDown() { SeasonStartForTests.usual() }
    func testTheLevelStopsAtOneHundred() throws {
        XCTAssertEqual(PlayerLevel.maxLevel, 100)
        XCTAssertEqual(PlayerLevel.level(forXP: PlayerLevel.threshold(100)), 100)
        XCTAssertEqual(PlayerLevel.level(forXP: PlayerLevel.threshold(100) * 10), 100)
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 1)
        e.update { s, _, _ in s.rest["lvl"] = .object(["xp": .number(Double(PlayerLevel.threshold(100) * 3))]) }
        let info: PlayerLevel.Info = PlayerLevel.info(e.state)
        XCTAssertEqual(info.level, 100)
        XCTAssertEqual(info.progress, 1)
        XCTAssertEqual(info.xpForNext, 0)
    }

    func testFranchiseNeedsALevelAndTheMapShowsIt() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5)
        let l: Int = LevelGates.level(.franchise)
        XCTAssertGreaterThan(l, 1)
        XCTAssertFalse(LevelGates.isOpen(.franchise, e.state))
        XCTAssertEqual(LevelGates.lockLine(.franchise), "Unlocks at level \(l)")
        e.update { s, _, _ in s.rest["lvl"] = .object(["xp": .number(Double(PlayerLevel.threshold(l)))]) }
        XCTAssertTrue(LevelGates.isOpen(.franchise, e.state))
        XCTAssertEqual(LevelGates.ladder().contains { $0.level == l && $0.unlocks.contains { $0.feature == .franchise } }, LaterFeatures.offers(.franchise))
    }

    func testEveryLevelFromTwoToOneHundredGivesGoldOnce() {
        XCTAssertEqual(LevelRewards.all.map { $0.level }, Array(2...100))
        XCTAssertTrue(LevelRewards.all.allSatisfy { $0.gold > 0 })
        XCTAssertEqual(LevelRewards.due(from: 1, to: 3).map { $0.level }, [2, 3])
        XCTAssertTrue(LevelRewards.due(from: 100, to: 100).isEmpty)
    }

    func testEarlyRewardsAreSmallAndLateOnesRicher() {
        let early: Int = LevelRewards.due(from: 1, to: 10).reduce(0) { $0 + $1.gold }
        let late: Int = LevelRewards.due(from: 60, to: 70).reduce(0) { $0 + $1.gold }
        XCTAssertLessThan(early, late)
        XCTAssertGreaterThan(LevelRewards.reward(at: 100)?.gold ?? 0, LevelRewards.reward(at: 99)?.gold ?? 0)
    }

    func testLevelOutfitsMatchTheirLevelAndGrowInQuality() throws {
        for r in LevelRewards.all {
            guard let id = r.outfit else { continue }
            let c: GoldCosmetic = try XCTUnwrap(GoldCosmetics.cosmetic(id), "\(id) is missing from gold_cosmetics.json")
            XCTAssertEqual(c.item.kind, .outfit, id)
            XCTAssertEqual(c.source, .level, id)
            XCTAssertEqual(c.value, String(r.level), id)
            XCTAssertFalse(c.art.isEmpty, id)
            if r.level > 7 && r.level <= 50 { XCTAssertLessThanOrEqual(c.rarity, BoxRarity.rare, "\(id) should be basic or rare") }
            if r.level > 60 { XCTAssertGreaterThanOrEqual(c.rarity, BoxRarity.epic, "\(id) should not be basic") }
        }
        XCTAssertTrue(LevelRewards.all.filter { $0.level <= 15 && $0.outfit != nil }.count >= 4, "a few cheap outfits come early")
        let top: GoldCosmetic? = LevelRewards.reward(at: 100)?.outfit.flatMap { GoldCosmetics.cosmetic($0) }
        XCTAssertEqual(top?.rarity, .legendary)
        XCTAssertEqual(LevelRewards.outfits(upTo: 5).count, LevelRewards.all.filter { $0.level <= 5 && $0.outfit != nil }.count + LevelRewards.skins(upTo: 5).count)
    }

    func testEveryLevelOutfitIsBoundAndNotTradable() {
        let skins: Set<String> = Set(LevelRewards.skins(upTo: Int.max))
        for c in GoldCosmetics.everything where c.source == .level {
            XCTAssertTrue(LevelRewards.isLevelOutfit(c.id) || skins.contains(c.id), "\(c.id) must be handed out by a level reward")
        }
        XCTAssertFalse(LevelRewards.outfitIDs.isEmpty)
        XCTAssertEqual(skins, ["card.charcoal", "card.navy", "card.silver", "screen.brickloft", "screen.tradingfloor",
                               "screen.steelwarehouse", "screen.bluerotunda", "screen.sunsetterrace", "screen.columnhall"])
        for id in LevelRewards.outfitIDs.union(skins) {
            XCTAssertTrue(TradeRules.isAccountBound(id), id)
            XCTAssertFalse(TradeRules.isSellable(ArtifactItem(defID: id, serial: 1)), id)
        }
    }

    func testEachLevelNamesTheCardsAndBackgroundsItUnlocks() {
        XCTAssertEqual(LevelRewards.skins(at: 14).map { LevelRewards.skinName($0) }, ["Steel warehouse screen background"])
        XCTAssertEqual(LevelRewards.skins(at: 10).map(\.id), ["card.navy"])
        XCTAssertTrue(LevelRewards.skins(at: 13).isEmpty)
        XCTAssertEqual(LevelRewards.cards(at: 4).map(\.id), ["card.c.navy"])
        XCTAssertEqual((1...PlayerLevel.maxLevel).flatMap { LevelRewards.skins(at: $0).map(\.id) }.sorted(), LevelRewards.skins(upTo: PlayerLevel.maxLevel).sorted())
    }

    func testALevelRewardIsOwnedAndWornOnceTheLevelIsReached() {
        var pass = SeasonPass(today: 0)
        XCTAssertFalse(pass.owns("screen.steelwarehouse", level: 13))
        XCTAssertEqual(pass.equip("screen.steelwarehouse", level: 13), .notOwned)
        XCTAssertTrue(pass.owns("screen.steelwarehouse", level: 14))
        XCTAssertEqual(pass.equip("screen.steelwarehouse", level: 14), .equipped)
        XCTAssertEqual(pass.equipped[SeasonReward.Kind.screenBackground.rawValue], "screen.steelwarehouse")
        XCTAssertEqual(pass.equip("card.navy", level: 10), .equipped)
        XCTAssertTrue(pass.owned.isEmpty)
        XCTAssertFalse(pass.owns("screen.shopstreet", level: PlayerLevel.maxLevel))
    }

    func testNoLevelHandsOutAProfileIcon() throws {
        let raw: JSONValue = ContentFile.load("progression", "level_rewards")
        for e in raw["rewards"].array { XCTAssertTrue(e["icon"].isNull, "level \(e["level"].int) still names an icon") }
    }
}
