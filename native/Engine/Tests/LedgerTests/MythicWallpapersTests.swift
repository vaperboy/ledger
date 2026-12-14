import XCTest
import GameCore
@testable import Simulation

final class MythicWallpapersTests: XCTestCase {
    private func release(_ on: Bool) { ServerPriceBook.shared.replace(on ? ["themed": ["released": 1]] : [:]) }

    override func setUp() { release(true) }
    override func tearDown() { release(false) }

    private let artFolder: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("App/Ledger/Resources/Content/art")

    private func exists(_ name: String) -> Bool {
        ["webp", "png", "jpg", "mp4"].contains { (ext: String) -> Bool in FileManager.default.fileExists(atPath: artFolder.appendingPathComponent(name + "." + ext).path) }
    }

    func testSixMythicWallpapersWithStillAndLoopOnDisk() {
        let all: [GoldCosmetic] = MythicWallpapers.all
        XCTAssertEqual(all.count, 6)
        for c in all {
            XCTAssertEqual(c.item.kind, .screenBackground)
            XCTAssertEqual(c.rarity, .mythic)
            XCTAssertTrue(exists(c.art), "still " + c.art)
            XCTAssertTrue(exists(c.art + ".loop"), "loop " + c.art)
        }
    }

    func testEveryThemedItemHasItsArtOnDisk() {
        let themed: [GoldCosmetic] = GoldCosmetics.everything.filter { $0.source == .themed }
        XCTAssertEqual(themed.count, 84)
        for c in themed {
            let candidates: [String] = c.item.kind == .backdrop ? [c.art, "backdrop." + c.art] : c.item.kind == .outfit ? [c.art] : [c.art, "flair." + c.art]
            XCTAssertTrue(candidates.contains { exists($0) }, c.id)
        }
    }

    func testMythicDropsOnlyFromEliteBoxes() {
        for kind in BoxKind.allCases {
            let elite: Bool = kind == .elite || kind.themed?.tier == .elite
            XCTAssertEqual(MythicWallpapers.drops(from: kind), elite, kind.rawValue)
        }
        release(false)
        for kind in BoxKind.allCases { XCTAssertFalse(MythicWallpapers.drops(from: kind), kind.rawValue) }
    }

    func testMythicChanceIsHalfAPercentInEliteAndNeverElsewhere() {
        let trials = 20_000
        for kind in [BoxKind.elite, .autumnElite, .pirateElite] {
            var hits = 0
            for i in 0..<trials {
                let r = BoxOdds.open(kind, pity: BoxPity(), ownedCosmetics: [], seed: "m\(kind.rawValue)\(i)").result
                if case .cosmetic(let id) = r.content, id.hasPrefix("screen.mythic.") {
                    hits += 1
                    XCTAssertEqual(r.rarity, .mythic)
                }
            }
            let share: Double = Double(hits) / Double(trials) * 100
            XCTAssertEqual(share, MythicWallpapers.percent, accuracy: 0.2, kind.rawValue)
        }
        for kind in [BoxKind.free, .cabinet, .grand, .eventElite, .autumnBasic, .autumnPremium, .cardElite] {
            for i in 0..<3_000 {
                let r = BoxOdds.open(kind, pity: BoxPity(), ownedCosmetics: [], seed: "n\(kind.rawValue)\(i)").result
                if case .cosmetic(let id) = r.content { XCTAssertFalse(id.hasPrefix("screen.mythic."), kind.rawValue) }
            }
        }
    }

    func testOwnedMythicIsNotDroppedAgainAndTablesStayUntouched() {
        let owned: Set<String> = Set(MythicWallpapers.all.map(\.id))
        for i in 0..<5_000 {
            let r = BoxOdds.open(.elite, pity: BoxPity(), ownedCosmetics: owned, seed: "o\(i)").result
            if case .cosmetic(let id) = r.content { XCTAssertFalse(owned.contains(id)) }
        }
        for kind in BoxKind.allCases {
            XCTAssertEqual(BoxOdds.rows(kind).reduce(0) { $0 + $1.weight }, BoxOdds.totalWeight, kind.rawValue)
            XCTAssertEqual(BoxOdds.disclosure(kind).reduce(0) { $0 + $1.percent }, 100, accuracy: 0.0001, kind.rawValue)
        }
        XCTAssertEqual(MythicWallpapers.disclosure(.elite)?.percent ?? 0, 0.5, accuracy: 0.0001)
        XCTAssertNil(MythicWallpapers.disclosure(.free))
    }

    func testMythicWallpapersStayOutOfShopAndNormalPools() {
        let ids: Set<String> = Set(MythicWallpapers.all.map(\.id))
        for r in BoxRarity.allCases { XCTAssertTrue(GoldCosmetics.boxPool(r, owned: []).filter { ids.contains($0.id) }.isEmpty) }
        XCTAssertTrue(GoldCosmetics.storeItems.filter { ids.contains($0.id) }.isEmpty)
        release(false)
        XCTAssertTrue(GoldCosmetics.visible().filter { ids.contains($0.id) }.isEmpty)
    }

    func testMythicSitsAboveLegendaryAndNoNormalBoxRowIsMythic() {
        XCTAssertGreaterThan(BoxRarity.mythic, .legendary)
        XCTAssertEqual(BoxRarity.allCases.last, .mythic)
        for kind in BoxKind.fixedCases + BoxKind.themedCases {
            XCTAssertFalse(BoxOdds.rows(kind).contains { $0.rarity == .mythic }, kind.rawValue)
        }
    }

    func testEliteBoxesNeverGiveCommon() {
        for kind in BoxKind.fixedCases + BoxKind.themedCases where kind.rawValue.hasSuffix("Elite") || kind == .elite {
            XCTAssertFalse(BoxOdds.rows(kind).contains { $0.rarity == .common }, kind.rawValue)
        }
    }
}
