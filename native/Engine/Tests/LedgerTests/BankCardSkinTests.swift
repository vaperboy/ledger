import XCTest
import GameCore
@testable import Simulation

final class BankCardSkinTests: XCTestCase {
    private static let skinIDs: [String] = [
        "card.gold", "card.charcoal", "card.navy", "card.forest", "card.burgundy", "card.silver",
        "card.copper", "card.teal", "card.gilt", "card.aurora", "card.alpine", "card.glass",
        "screen.default", "screen.dawn", "screen.sand", "screen.fog", "screen.brickloft", "screen.harbour",
        "screen.citynight", "screen.library", "screen.tradingfloor", "screen.aurorapeaks", "screen.velvetvault", "screen.yachtsunset",
        "screen.marblelobby", "screen.clayarches", "screen.steelpanels", "screen.glassgallery", "screen.lilacalcove",
        "screen.skylinewindows", "screen.lampnook", "screen.honeymarble", "screen.shopstreet", "screen.goldchamber",
        "screen.steelwarehouse", "screen.bluerotunda", "screen.sunsetterrace", "screen.columnhall",
    ]

    private func reward(_ id: String) -> SeasonReward? {
        SeasonRewards.everything.first { $0.id == id }
    }

    func testTheTwoKindsExistAndAreEquippable() {
        XCTAssertTrue(SeasonReward.Kind.bankCard.isEquippable)
        XCTAssertTrue(SeasonReward.Kind.screenBackground.isEquippable)
        XCTAssertEqual(SeasonReward.Kind.bankCard.label, "Bank card")
        XCTAssertEqual(SeasonReward.Kind.screenBackground.label, "Screen background")
    }

    func testEveryRowHasUniqueIdRarityAndSource() {
        XCTAssertEqual(Set(Self.skinIDs).count, 38)
        let rows = GoldCosmetics.everything.filter { Self.skinIDs.contains($0.id) }
        XCTAssertEqual(rows.count, 32)
        XCTAssertEqual(Set(rows.map(\.id)).count, 32)
        XCTAssertTrue(rows.allSatisfy { $0.source == .free || $0.source == .store || $0.source == .level || $0.source == .box || $0.source == .event })
        XCTAssertEqual(Set(SeasonRewards.everything.map(\.id)).intersection(Self.skinIDs).count, 6)
        XCTAssertTrue(GoldCosmetics.retired.allSatisfy { !Self.skinIDs.contains($0.id) })
        XCTAssertEqual(Set(EventBoxes.cosmetics.map(\.id)).intersection(Self.skinIDs), ["card.alpine", "screen.aurorapeaks", "screen.velvetvault"])
    }

    func testCardSkinsNumberTwelveAndBackgroundsTwentySix() {
        let all = Set((GoldCosmetics.everything.map(\.item) + SeasonRewards.everything).map(\.id))
        let cards = Self.skinIDs.filter { $0.hasPrefix("card.") && all.contains($0) }
        let backgrounds = Self.skinIDs.filter { $0.hasPrefix("screen.") && all.contains($0) }
        XCTAssertEqual(cards.count, 12)
        XCTAssertEqual(backgrounds.count, 26)
    }

    func testEveryBackgroundHasAPictureADimAndAGlassTint() throws {
        var root: URL = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        let app: URL = root.appendingPathComponent("App/Ledger")
        let art: [String] = try FileManager.default.contentsOfDirectory(atPath: app.appendingPathComponent("Resources/Content/art").path)
        let stems: Set<String> = Set(art.map { ($0 as NSString).deletingPathExtension })
        let dims: String = try String(contentsOf: app.appendingPathComponent("Design/Surfaces/MBBackgroundDim.swift"), encoding: .utf8)
        let tints: String = try String(contentsOf: app.appendingPathComponent("Design/Surfaces/MBGlassTintTable.swift"), encoding: .utf8)
        let everything: [SeasonReward] = GoldCosmetics.everything.map(\.item) + SeasonRewards.everything
        let backgrounds: [SeasonReward] = everything.filter { $0.kind == .screenBackground }
        XCTAssertEqual(Set(backgrounds.map(\.id)).count, backgrounds.count)
        for r in backgrounds {
            let names: [String] = ["backdrop." + r.id, "backdrop." + r.id + ".tall", r.art, "backdrop." + r.art, "backdrop." + r.art + ".tall"]
            XCTAssertTrue(names.contains { stems.contains($0) }, "\(r.id) has no picture")
            XCTAssertTrue(dims.contains("\"\(r.id)\":"), "\(r.id) has no dim strength")
            XCTAssertTrue(tints.contains("\"\(r.id)\":"), "\(r.id) has no glass tint")
        }
    }

    func testEveryCatalogueRowNamesARealSource() {
        for row in ContentFile.load("cosmetics", "gold_cosmetics")["cosmetics"].array {
            XCTAssertNotNil(GoldCosmetic.Source(rawValue: row["source"].string), row["id"].string)
        }
    }

    func testThePlacePicturesSoldAsBackgroundsKeepOnePictureEach() {
        let places: [SeasonReward] = GoldCosmetics.everything.map(\.item).filter { $0.art.hasPrefix("ground.") }
        XCTAssertEqual(places.count, 14)
        XCTAssertEqual(Set(places.map(\.art)).count, 14)
    }

    func testSeasonRowsSitAtTheTiersTheTableNames() {
        let gilt = reward("card.gilt")
        XCTAssertEqual(gilt?.season, 1)
        XCTAssertEqual(gilt?.tier, 23)
        XCTAssertEqual(gilt?.premium, true)
        let aurora = reward("card.aurora")
        XCTAssertEqual(aurora?.season, 2)
        XCTAssertEqual(aurora?.tier, 12)
        XCTAssertEqual(aurora?.premium, false)
        let dawn = reward("screen.dawn")
        XCTAssertEqual(dawn?.season, 1)
        XCTAssertEqual(dawn?.tier, 5)
        XCTAssertEqual(dawn?.premium, true)
        let sand = reward("screen.sand")
        XCTAssertEqual(sand?.season, 1)
        XCTAssertEqual(sand?.tier, 23)
        XCTAssertEqual(sand?.premium, false)
        let harbour = reward("screen.harbour")
        XCTAssertEqual(harbour?.season, 1)
        XCTAssertEqual(harbour?.tier, 21)
        XCTAssertEqual(harbour?.premium, true)
        let yacht = reward("screen.yachtsunset")
        XCTAssertEqual(yacht?.season, 3)
        XCTAssertEqual(yacht?.tier, 49)
        XCTAssertEqual(yacht?.premium, true)
    }

    func testStoreSkinsShowThePriceTheServerCharges() {
        let sold: [GoldCosmetic] = GoldCosmetics.everything.filter { $0.source == .store && ($0.item.kind == .bankCard || $0.item.kind == .screenBackground) }
        XCTAssertFalse(sold.isEmpty)
        for c in sold {
            XCTAssertEqual(StoreRotation.price(c), GoldCosmetics.storePrice(c.rarity), c.id)
        }
    }
}
