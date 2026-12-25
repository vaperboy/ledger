import XCTest
@testable import Simulation

final class BoxOpeningKeepTests: XCTestCase {

    override func setUp() { SeasonStartForTests.runningNow() }
    override func tearDown() { SeasonStartForTests.usual() }
    private var wearable: [GoldCosmetic] {
        BoxRarity.allCases.flatMap { GoldCosmetics.boxPool($0, owned: []) }.filter { $0.item.kind.isEquippable && $0.item.fitsPlayerCard }
    }

    func testOpeningKeepsEveryWearableWithoutPuttingItOn() {
        XCTAssertFalse(wearable.isEmpty)
        for c in wearable {
            var p = SeasonPass(today: SeasonCatalog.today())
            p.equipped = [:]
            p.keep([BoxResult(rarity: c.rarity, content: .cosmetic(c.id), guaranteed: false)])
            XCTAssertTrue(p.owned.contains(c.id), c.id)
            XCTAssertTrue(p.equipped.isEmpty, "\(c.id) was put on when the box opened")
        }
    }

    func testOpeningLeavesWhatIsWornAlone() {
        let kinds = Dictionary(grouping: wearable, by: { $0.item.kind })
        for (_, list) in kinds where list.count >= 2 {
            var p = SeasonPass(today: SeasonCatalog.today())
            p.grantOwned(list[0].id)
            let worn = p.equipped
            p.keep(list.dropFirst().map { BoxResult(rarity: $0.rarity, content: .cosmetic($0.id), guaranteed: false) })
            XCTAssertEqual(p.equipped, worn)
            for c in list.dropFirst() { XCTAssertTrue(p.owned.contains(c.id), c.id) }
        }
    }

    func testTenBoxesOfMixedPrizesEquipNothing() {
        var p = SeasonPass(today: SeasonCatalog.today())
        p.equipped = [:]
        let prizes: [BoxResult] = wearable.prefix(6).map { BoxResult(rarity: $0.rarity, content: .cosmetic($0.id), guaranteed: false) }
            + [BoxResult(rarity: .common, content: .gold(5, doubled: false), guaranteed: false),
               BoxResult(rarity: .rare, content: .money(100), guaranteed: false),
               BoxResult(rarity: .epic, content: .artifact(ArtifactItem(defID: "x", serial: 1)), guaranteed: false)]
        p.keep(prizes)
        XCTAssertTrue(p.equipped.isEmpty)
    }

    func testUnknownPrizeIsNotKept() {
        var p = SeasonPass(today: SeasonCatalog.today())
        p.keep([BoxResult(rarity: .rare, content: .cosmetic("nonsense"), guaranteed: false)])
        XCTAssertFalse(p.owned.contains("nonsense"))
    }

    func testEquipAfterKeepingPutsItOn() {
        guard let c = wearable.first else { return XCTFail("no wearable box prize") }
        var p = SeasonPass(today: SeasonCatalog.today())
        p.equipped = [:]
        p.keep([BoxResult(rarity: c.rarity, content: .cosmetic(c.id), guaranteed: false)])
        XCTAssertEqual(p.equip(c.id), .equipped)
        XCTAssertEqual(p.equipped[c.item.kind.rawValue], c.id)
    }
}

final class BoxAgainTests: XCTestCase {
    func testFreeBoxWithNoneLeftOffersNothing() {
        XCTAssertEqual(BoxAgain.offer(count: 1, stock: 0, gold: 5_000, price: 0), .none)
        XCTAssertFalse(BoxAgain.offer(count: 1, stock: 0, gold: 0, price: 0).canOpen)
    }

    func testFreeBoxInStockOpensFromStock() {
        XCTAssertEqual(BoxAgain.offer(count: 1, stock: 2, gold: 0, price: 0), .fromStock(count: 1, left: 2))
    }

    func testTenFreeBoxesWithFewerLeftOpensWhatIsLeft() {
        XCTAssertEqual(BoxAgain.offer(count: 10, stock: 3, gold: 0, price: 0), .fromStock(count: 3, left: 3))
        XCTAssertEqual(BoxAgain.offer(count: 10, stock: 0, gold: 900, price: 0), .none)
    }

    func testPaidBoxUsesStockFirst() {
        XCTAssertEqual(BoxAgain.offer(count: 1, stock: 1, gold: 0, price: 120), .fromStock(count: 1, left: 1))
    }

    func testPaidBoxBoughtWithEnoughGold() {
        XCTAssertEqual(BoxAgain.offer(count: 1, stock: 0, gold: 120, price: 120), .forGold(count: 1, cost: 120))
        XCTAssertEqual(BoxAgain.offer(count: 10, stock: 4, gold: 1_000, price: 120), .forGold(count: 10, cost: 720))
    }

    func testPaidBoxWithoutEnoughGoldCannotOpen() {
        let a = BoxAgain.offer(count: 1, stock: 0, gold: 119, price: 120)
        XCTAssertEqual(a, .needsGold(count: 1, cost: 120))
        XCTAssertFalse(a.canOpen)
    }

    func testAfterTenPaidBoxesWithGoldForOnlyOneOffersOne() {
        XCTAssertEqual(BoxAgain.next(after: 10, stock: 0, gold: 150, price: 120), .forGold(count: 1, cost: 120))
        XCTAssertEqual(BoxAgain.next(after: 10, stock: 0, gold: 100, price: 120), .needsGold(count: 10, cost: 1_200))
        XCTAssertEqual(BoxAgain.next(after: 10, stock: 10, gold: 0, price: 120), .fromStock(count: 10, left: 10))
    }

    func testAfterTheLastFreeBoxNothingIsOffered() {
        XCTAssertEqual(BoxAgain.next(after: 1, stock: 0, gold: 9_999, price: 0), .none)
        XCTAssertEqual(BoxAgain.next(after: 10, stock: 0, gold: 9_999, price: 0), .none)
    }

    func testAnOfferThatCostsGoldNeverCostsZero() {
        for price in [0, 1, 50, 300] {
            for stock in 0...12 {
                for count in [1, 10] {
                    for gold in [0, 60, 5_000] {
                        let a = BoxAgain.offer(count: count, stock: stock, gold: gold, price: price)
                        if case .forGold(_, let cost) = a { XCTAssertGreaterThan(cost, 0) }
                        if case .needsGold(_, let cost) = a { XCTAssertGreaterThan(cost, 0) }
                        if a.canOpen, a.cost == 0 { XCTAssertGreaterThanOrEqual(stock, a.count) }
                        if a.canOpen, a.cost > 0 { XCTAssertLessThanOrEqual(a.cost, gold) }
                        if price == 0 { XCTAssertEqual(a.cost, 0) }
                    }
                }
            }
        }
    }
}

final class BoxStockTests: XCTestCase {
    func testDayDropsAddTheirOwnKind() {
        let stock = BoxStock.adding([.grand, .cabinet, .free, .grand], to: ["free": 1])
        XCTAssertEqual(stock["free"], 2)
        XCTAssertEqual(stock["grand"], 2)
        XCTAssertEqual(stock["cabinet"], 1)
        XCTAssertNil(stock["elite"])
    }

    func testNoDropsChangeNothing() {
        XCTAssertEqual(BoxStock.adding([], to: ["free": 3]), ["free": 3])
    }

    func testDayDropsNeverBecomeFreeBoxes() {
        for kind in BoxKind.allCases where kind != .free {
            XCTAssertNil(BoxStock.adding([kind], to: [:])["free"], "\(kind) was counted as a free box")
        }
    }
}
