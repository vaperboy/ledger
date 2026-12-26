import XCTest
import Simulation
@testable import CharacterArt

final class UndrawnTests: XCTestCase {
    func testAnOwnedOutfitWithoutADrawingCanStillBeSold() throws {
        let undrawn = GoldCosmetics.everything.filter { !GoldCosmetics.isDrawn($0.id) && $0.source == .store }
        XCTAssertTrue(undrawn.contains { LookTrade.trades($0) })
    }

    func testAnOwnedOutfitWithoutADrawingStaysOwned() {
        var pass = SeasonPass(today: SeasonCatalog.today())
        pass.grantOwned("outfit.aviator")
        XCTAssertFalse(GoldCosmetics.isDrawn("outfit.aviator"))
        XCTAssertTrue(pass.owned.contains("outfit.aviator"))
        XCTAssertTrue(pass.owns("outfit.aviator", level: 1))
    }

    func testTheServerListIsTheSameList() throws {
        var root = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let sql = try String(contentsOf: root.appendingPathComponent("supabase/migrations/0596_undrawn_outfits.sql"), encoding: .utf8)
        let listed = sql.components(separatedBy: "  ('outfit.").dropFirst().compactMap { $0.components(separatedBy: "'").first }.map { "outfit." + $0 }
        XCTAssertEqual(Set(listed), GoldCosmetics.undrawn)
    }

    private func manifest() throws -> CharacterManifest {
        let url = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent()
            .appendingPathComponent("../../../App/Ledger/Resources/Content/art/character/characters.json").standardized
        return try XCTUnwrap(CharacterManifest.decode(Data(contentsOf: url)))
    }

    func testTheUndrawnListIsExactlyWhatCannotBeDrawn() throws {
        let manifest = try manifest()
        let outfits = (GoldCosmetics.everything.map(\.item) + SeasonRewards.everything).filter { $0.kind == .outfit }.map(\.id)
        XCTAssertEqual(GoldCosmetics.undrawn, Set(outfits.filter { !manifest.isDrawn($0) }))
    }

    func testNoBoxShelfOrDealCanGiveAnUndrawnOutfit() {
        XCTAssertFalse(GoldCosmetics.undrawn.isEmpty)
        for rarity in BoxRarity.allCases {
            XCTAssertTrue(GoldCosmetics.boxPool(rarity, owned: []).allSatisfy { GoldCosmetics.isDrawn($0.id) })
        }
        XCTAssertTrue(StoreRotation.eligible().allSatisfy { GoldCosmetics.isDrawn($0.id) })
        for day in stride(from: 0, to: 400, by: 7) {
            for kind in [BoxKind.eventBasic, .eventPremium, .eventElite] {
                for rarity in [BoxRarity.epic, .legendary] {
                    XCTAssertTrue(EventBoxes.pool(kind, rarity, owned: [], day: EventBoxes.utcDay() + day).allSatisfy { GoldCosmetics.isDrawn($0.id) })
                }
            }
        }
    }

    func testEveryEventBoxStillHasSomethingAtEachRarityItPromises() {
        for day in stride(from: 0, to: 400, by: 7) {
            for kind in [BoxKind.eventBasic, .eventPremium, .eventElite] {
                for row in BoxOdds.rows(kind) where row.prize == .cosmetic && (row.rarity == .epic || row.rarity == .legendary) && row.weight > 0 {
                    XCTAssertFalse(EventBoxes.pool(kind, row.rarity, owned: [], day: EventBoxes.utcDay() + day).isEmpty, "\(kind) \(row.rarity) \(day)")
                }
            }
        }
    }

    func testAPassTierWithAnUndrawnOutfitWaits() throws {
        let today = SeasonCatalog.today()
        var pass = SeasonPass(today: today)
        pass.boughtTiers = SeasonPass.tierCount
        var held = 0, open = 0
        for tier in 1...SeasonPass.tierCount {
            for track in [SeasonPass.Track.free, .premium] {
                guard let reward = pass.reward(track, tier: tier), reward.kind == .outfit else { continue }
                if GoldCosmetics.isDrawn(reward.id) {
                    open += 1
                    XCTAssertTrue(pass.canClaim(track, tier: tier, isPlus: true), reward.id)
                } else {
                    held += 1
                    XCTAssertFalse(pass.canClaim(track, tier: tier, isPlus: true), reward.id)
                    XCTAssertEqual(pass.claim(track, tier: tier, isPlus: true, today: today), .noReward, reward.id)
                    XCTAssertFalse(pass.owned.contains(reward.id), reward.id)
                }
            }
        }
        XCTAssertGreaterThan(held + open, 0)
    }
}
