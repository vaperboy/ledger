import XCTest
import GameCore
@testable import Simulation

final class ThemedBoxesTests: XCTestCase {
    private func release(_ on: Bool) { ServerPriceBook.shared.replace(on ? ["themed": ["released": 1]] : [:]) }

    override func setUp() { release(false) }
    override func tearDown() { release(false) }

    private let minimums: [EventTier: [BoxRarity: Int]] = [
        .basic: [.common: 2, .rare: 2, .epic: 1, .legendary: 0],
        .premium: [.common: 2, .rare: 2, .epic: 2, .legendary: 1],
        .elite: [.common: 2, .rare: 2, .epic: 3, .legendary: 2]
    ]

    private var movedExisting: [String] {
        ThemedBoxes.itemTheme.keys.filter { (id: String) -> Bool in
            guard let c = GoldCosmetics.cosmetic(id) else { return false }
            return c.source == .box || c.source == .store
        }.sorted()
    }

    func testSwitchOffHidesTheBoxesTheItemsAndTheExclusivity() {
        XCTAssertFalse(ThemedBoxes.released)
        XCTAssertEqual(BoxKind.allCases, BoxKind.fixedCases)
        XCTAssertTrue(BoxKind.themedBoxes.isEmpty)
        XCTAssertEqual(ThemedBoxes.all.count, 54)
        let themedItems: [GoldCosmetic] = GoldCosmetics.everything.filter { $0.source == .themed }
        XCTAssertEqual(themedItems.count, 84)
        let shown: Set<String> = Set(GoldCosmetics.visible().map(\.id))
        for c in themedItems { XCTAssertFalse(shown.contains(c.id), c.id) }
        let shelf: Set<String> = Set(GoldCosmetics.storeItems.map(\.id))
        for id in movedExisting {
            guard let c = GoldCosmetics.cosmetic(id) else { continue }
            XCTAssertTrue(GoldCosmetics.boxPool(c.rarity, owned: []).contains { $0.id == id }, "\(id) stays in the normal boxes")
            if c.source == .store { XCTAssertTrue(shelf.contains(id), "\(id) stays in the shop") }
        }
    }

    func testSwitchOnShowsFiftyFourBoxesAtThreePrices() {
        release(true)
        XCTAssertEqual(BoxKind.themedBoxes.count, 54)
        XCTAssertEqual(BoxKind.themedCases.count, 54)
        XCTAssertEqual(ThemedBoxes.themeIDs.count, 18)
        for theme in ThemedBoxes.themeIDs {
            let prices: [Int] = ThemedBoxes.boxes(theme: theme).compactMap { $0.kind?.price }
            XCTAssertEqual(prices, [40, 110, 260], theme)
        }
        for kind in BoxKind.themedBoxes {
            XCTAssertTrue(kind.isPaid)
            XCTAssertFalse(kind.isEvent)
            XCTAssertFalse(kind.isCardPack)
            XCTAssertFalse(BoxKind.standard.contains(kind))
            XCTAssertNotEqual(kind.theme, ItemThemes.classicID)
            XCTAssertTrue(ItemThemes.isKnown(kind.theme), kind.rawValue)
        }
        let shown: Set<String> = Set(GoldCosmetics.visible().map(\.id))
        for c in GoldCosmetics.everything where c.source == .themed { XCTAssertTrue(shown.contains(c.id), c.id) }
    }

    func testPaidBoxRulesHoldWithTheSwitchOffAndOn() {
        for on in [false, true] {
            release(on)
            for kind in BoxKind.allCases {
                XCTAssertEqual(BoxOdds.rows(kind).reduce(0) { $0 + $1.weight }, BoxOdds.totalWeight, "\(kind) weights")
                XCTAssertTrue(BoxOdds.isFair(kind), "\(kind) must return less gold than it costs")
                XCTAssertEqual(BoxOdds.disclosure(kind).reduce(0) { $0 + $1.percent }, 100, accuracy: 0.0001)
                XCTAssertEqual(BoxOdds.disclosure(kind).count, BoxOdds.rows(kind).count)
            }
            for kind in BoxKind.allCases where kind.isPaid {
                XCTAssertLessThan(BoxOdds.expectedGold(kind), Double(kind.price) / 10, "\(kind)")
                XCTAssertLessThan(BoxOdds.largestGold(kind), kind.price, "\(kind)")
                XCTAssertLessThanOrEqual(BoxOdds.moneyPercent(kind), 5, "\(kind)")
                XCTAssertLessThanOrEqual(BoxOdds.largestMoney(kind), BoxOdds.moneyCap, "\(kind)")
            }
        }
    }

    func testEveryThemeIsAFamilyOfThreeWithRisingPriceAndOdds() {
        release(true)
        func share(_ k: BoxKind, _ r: BoxRarity) -> Double { BoxOdds.rarityPercent(k).first { $0.rarity == r }?.percent ?? 0 }
        func epicUp(_ k: BoxKind) -> Double { share(k, .epic) + share(k, .legendary) }
        var covered: Set<BoxKind> = []
        for theme in ThemedBoxes.themeIDs {
            let f: [BoxKind] = ThemedBoxes.boxes(theme: theme).compactMap { $0.kind }
            XCTAssertEqual(f.count, 3, theme)
            covered.formUnion(f)
            XCTAssertEqual(f.map(\.price), f.map(\.price).sorted(), theme)
            XCTAssertEqual(Set(f.map(\.price)).count, 3, theme)
            XCTAssertLessThan(epicUp(f[0]), epicUp(f[1]), theme)
            XCTAssertLessThan(epicUp(f[1]), epicUp(f[2]), theme)
            XCTAssertLessThan(share(f[1], .legendary), share(f[2], .legendary), theme)
            XCTAssertEqual(share(f[0], .legendary), 0, theme)
        }
        XCTAssertEqual(covered, Set(BoxKind.themedBoxes))
        let usual: [BoxKind] = [.cabinet, .grand, .elite]
        for f in ThemedBoxes.all where f.kind != nil { XCTAssertGreaterThan(f.kind?.price ?? 0, usual[EventTier.allCases.firstIndex(of: f.tier) ?? 0].price) }
    }

    func testEveryTierListHasEnoughItemsForItsOdds() {
        for box in ThemedBoxes.all {
            guard let kind = box.kind else { XCTFail(box.id); continue }
            XCTAssertEqual(Set(box.items).count, box.items.count, box.id)
            for (rarity, minimum) in minimums[box.tier] ?? [:] {
                let pool: [GoldCosmetic] = ThemedBoxes.pool(kind, rarity, owned: [])
                XCTAssertGreaterThanOrEqual(pool.count, minimum, "\(box.id) \(rarity)")
            }
            XCTAssertEqual(box.items.compactMap { GoldCosmetics.cosmetic($0) }.count, box.items.count, "\(box.id) has an unknown item")
            let rows: [BoxRow] = BoxOdds.rows(kind)
            for row in rows where row.prize == .cosmetic { XCTAssertFalse(ThemedBoxes.pool(kind, row.rarity, owned: []).isEmpty, "\(box.id) \(row.rarity)") }
        }
    }

    func testEveryItemBelongsToOneThemeOnly() {
        var themes: [String: Set<String>] = [:]
        for box in ThemedBoxes.all { for id in box.items { themes[id, default: []].insert(box.themeID) } }
        for (id, set) in themes { XCTAssertEqual(set.count, 1, id) }
        XCTAssertEqual(Set(themes.keys), Set(ThemedBoxes.itemTheme.keys))
        let usedNew: Set<String> = Set(themes.keys.filter { GoldCosmetics.cosmetic($0)?.source == .themed })
        let allNew: Set<String> = Set(GoldCosmetics.everything.filter { $0.source == .themed }.map(\.id))
        XCTAssertEqual(usedNew, allNew)
        let arts: [String] = GoldCosmetics.everything.filter { $0.source == .themed }.map(\.art)
        XCTAssertEqual(Set(arts).count, arts.count)
    }

    func testThemedBoxesDropOnlyTheirOwnItems() {
        release(true)
        for kind in BoxKind.themedBoxes {
            let items: Set<String> = Set(kind.themed?.items ?? [])
            var cosmetics = 0
            for n in 0..<150 {
                if case .cosmetic(let id) = BoxOdds.open(kind, pity: BoxPity(), ownedCosmetics: [], seed: "t\(n)").result.content {
                    cosmetics += 1
                    XCTAssertTrue(items.contains(id), "\(kind) dropped \(id)")
                }
            }
            XCTAssertGreaterThan(cosmetics, 40, "\(kind)")
        }
    }

    func testAThemedBoxGivesANormalPoolItemOfTheSameRarityWhenEverythingIsOwned() {
        release(true)
        let owned: Set<String> = Set(ThemedBoxes.itemTheme.keys)
        var seen = 0
        for n in 0..<400 {
            let out = BoxOdds.open(.pirateElite, pity: BoxPity(), ownedCosmetics: owned, seed: "o\(n)")
            if case .cosmetic(let id) = out.result.content {
                seen += 1
                XCTAssertNil(ThemedBoxes.itemTheme[id], id)
                XCTAssertEqual(GoldCosmetics.cosmetic(id)?.rarity, out.result.rarity)
            }
        }
        XCTAssertGreaterThan(seen, 100)
    }

    func testThemedItemsLeaveTheShopAndTheNormalBoxesOnlyWhenReleased() {
        release(true)
        let moved: [String] = movedExisting
        XCTAssertEqual(moved.count, 78)
        let shelf: Set<String> = Set(GoldCosmetics.storeItems.map(\.id))
        let eligible: Set<String> = Set(StoreRotation.eligible().map(\.id))
        for id in moved {
            guard let c = GoldCosmetics.cosmetic(id) else { continue }
            XCTAssertFalse(GoldCosmetics.boxPool(c.rarity, owned: []).contains { $0.id == id }, id)
            XCTAssertFalse(shelf.contains(id), id)
            XCTAssertFalse(eligible.contains(id), id)
        }
        for kind in [BoxKind.cabinet, .grand, .elite] {
            for n in 0..<1_500 {
                if case .cosmetic(let id) = BoxOdds.open(kind, pity: BoxPity(), ownedCosmetics: [], seed: "n\(n)").result.content {
                    XCTAssertNil(ThemedBoxes.itemTheme[id], "\(kind) dropped \(id)")
                }
            }
        }
    }

    func testTheNormalBoxesAndTheShopStillHaveEnoughItemsAfterTheMove() {
        release(true)
        for rarity in BoxRarity.ordinary {
            XCTAssertGreaterThanOrEqual(GoldCosmetics.boxPool(rarity, owned: []).count, 15, "normal boxes \(rarity)")
        }
        let shop: [GoldCosmetic] = StoreRotation.eligible()
        for rarity in [BoxRarity.common, .rare, .epic] {
            XCTAssertGreaterThanOrEqual(shop.filter { $0.rarity == rarity }.count, 12, "shop \(rarity)")
        }
        XCTAssertEqual(StoreRotation.pick(day: 1).count, StoreRotation.size)
    }

    func testPityStillGuaranteesARareInAThemedBox() {
        release(true)
        var pity = BoxPity()
        for _ in 0..<(BoxPity.threshold - 1) { pity.record(.common) }
        for n in 0..<100 {
            let out = BoxOdds.open(.celestialBasic, pity: pity, ownedCosmetics: [], seed: "p\(n)")
            XCTAssertTrue(out.result.guaranteed)
            XCTAssertGreaterThanOrEqual(out.result.rarity, .rare)
            if case .cosmetic(let id) = out.result.content { XCTAssertNotNil(ThemedBoxes.itemTheme[id]) } else { XCTFail("a guaranteed prize is an item") }
        }
    }
}
