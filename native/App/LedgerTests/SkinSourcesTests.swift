import XCTest
import Simulation
@testable import Ledger

@MainActor
final class SkinSourcesTests: XCTestCase {
    func testEveryStoreSkinHasAPrice() {
        let ids: [String] = ["card.forest", "card.burgundy", "card.copper", "screen.fog", "screen.citynight"]
        for id in ids {
            let cosmetic: GoldCosmetic? = GoldCosmetics.cosmetic(id)
            let price: Int? = cosmetic?.price
            XCTAssertNotNil(price, id)
            XCTAssertEqual(price, cosmetic.flatMap { (c: GoldCosmetic) -> Int? in GoldCosmetics.storePrice(c.rarity) }, id)
            if case .store(let gold)? = MBSkinCatalog.item(id)?.source { XCTAssertEqual(gold, price, id) } else { XCTFail(id) }
        }
    }

    func testSeasonRowsAtTheirTiers() {
        let rows: [(String, Int, Int, Bool)] = [("card.gilt", 1, 23, true), ("card.aurora", 2, 12, false), ("screen.dawn", 1, 5, true),
                                                ("screen.sand", 1, 23, false), ("screen.harbour", 1, 21, true), ("screen.yachtsunset", 3, 49, true)]
        for (id, season, tier, premium) in rows {
            XCTAssertEqual(MBSkinCatalog.item(id)?.source, .season(number: season, tier: tier, premium: premium), id)
        }
    }

    func testThemedChestPoolsHaveSkins() {
        for theme in ["alpine", "heist"] {
            let pool: [GoldCosmetic] = EventBoxes.cosmetics.filter { $0.item.theme == theme }
            XCTAssertTrue(pool.contains { $0.item.kind == .bankCard || $0.item.kind == .screenBackground }, theme)
        }
    }

    func testDuplicateBecomesGold() {
        let owned: Set<String> = ["card.forest"]
        for rarity in [BoxRarity.common, .rare, .epic, .legendary] {
            XCTAssertFalse(GoldCosmetics.boxPool(rarity, owned: owned).contains { $0.id == "card.forest" })
        }
    }

    func testLevelSkinsUnlockAtTheirLevel() {
        XCTAssertTrue(LevelRewards.skins(upTo: 10).contains("card.navy"))
        XCTAssertFalse(LevelRewards.skins(upTo: 9).contains("card.navy"))
    }
}
