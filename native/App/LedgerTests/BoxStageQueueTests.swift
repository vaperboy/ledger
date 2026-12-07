import XCTest
import Simulation
@testable import Ledger

@MainActor
final class BoxStageQueueTests: XCTestCase {
    func testOpenAllCountsEveryBoxAndOffersNoSecondRound() {
        let queue = BoxQueue(stock: ["free": 2, "cabinet": 1]) { _ in true }
        let model = BoxStageModel(request: .all(queue))
        XCTAssertEqual(model.kind, .free)
        XCTAssertTrue(model.isAll)
        XCTAssertEqual(model.count, 3)
        XCTAssertEqual(model.again, .none)
    }

    func testOpeningStartsWaitingWithoutATap() {
        let model = BoxStageModel(request: .open(.free, count: 1))
        XCTAssertEqual(model.phase, .waiting)
        XCTAssertFalse(model.canClose)
    }

    func testRevealShowsTheBestRarityAndSkipLandsAtOnce() {
        let model = BoxStageModel(request: .open(.free, count: 1))
        model.reduce = true
        model.reveal([BoxResult(rarity: .epic, content: .gold(5, doubled: false), guaranteed: false)], completed: [])
        XCTAssertEqual(model.phase, .reveal)
        XCTAssertEqual(model.cinema.rarity, .epic)
        model.skip()
        XCTAssertEqual(model.phase, .shown)
        XCTAssertTrue(model.frame(at: Date()).landed)
        XCTAssertTrue(model.canClose)
    }

    func testTenPrizesRevealAsAFan() {
        let model = BoxStageModel(request: .open(.free, count: 10))
        let one = BoxResult(rarity: .rare, content: .gold(5, doubled: false), guaranteed: false)
        model.reveal(Array(repeating: one, count: 10), completed: [])
        XCTAssertTrue(model.multi)
        model.skip()
        XCTAssertEqual(model.flipped, 10)
        XCTAssertNotNil(model.pick)
    }

    func testRequestIdsSeparateQueues() {
        let a = BoxStageRequest.all(BoxQueue(kind: .free, count: 2))
        let b = BoxStageRequest.all(BoxQueue(kind: .free, count: 3))
        XCTAssertNotEqual(a, b)
        XCTAssertEqual(a, BoxStageRequest.all(BoxQueue(kind: .free, count: 2)))
    }
}

@MainActor
final class BoxOpenAgainTests: XCTestCase {
    private var paid: BoxKind { BoxKind.standard.first { $0.isPaid } ?? .cabinet }

    func testLastFreeBoxOffersNothing() {
        XCTAssertEqual(BoxStageModel.again(kind: .free, count: 1, stock: 0, gold: 10_000, paidAllowed: true), .none)
        XCTAssertEqual(BoxStageModel.again(kind: .free, count: 10, stock: 0, gold: 10_000, paidAllowed: true), .none)
    }

    func testFreeBoxesLeftOpenFromStock() {
        XCTAssertEqual(BoxStageModel.again(kind: .free, count: 1, stock: 2, gold: 0, paidAllowed: true), .fromStock(count: 1, left: 2))
        XCTAssertEqual(BoxStageModel.again(kind: .free, count: 10, stock: 4, gold: 0, paidAllowed: true), .fromStock(count: 4, left: 4))
    }

    func testPaidBoxCostsItsRealPrice() {
        let k: BoxKind = paid
        XCTAssertGreaterThan(k.price, 0)
        XCTAssertEqual(BoxStageModel.again(kind: k, count: 1, stock: 0, gold: k.price, paidAllowed: true), .forGold(count: 1, cost: k.price))
        XCTAssertEqual(BoxStageModel.again(kind: k, count: 1, stock: 0, gold: k.price - 1, paidAllowed: true), .needsGold(count: 1, cost: k.price))
        XCTAssertEqual(BoxStageModel.again(kind: k, count: 1, stock: 1, gold: 0, paidAllowed: true), .fromStock(count: 1, left: 1))
    }

    func testPaidBoxesWhereTheyAreNotSoldOfferNothing() {
        XCTAssertEqual(BoxStageModel.again(kind: paid, count: 1, stock: 3, gold: 10_000, paidAllowed: false), .none)
    }

    func testNoOfferEverReadsZeroGold() {
        for kind in BoxKind.allCases {
            for stock in [0, 1, 9, 10, 11] {
                for gold in [0, 50, 100_000] {
                    for count in [1, 10] {
                        let a: BoxAgain = BoxStageModel.again(kind: kind, count: count, stock: stock, gold: gold, paidAllowed: true)
                        if case .forGold(_, let cost) = a { XCTAssertGreaterThan(cost, 0, "\(kind)") }
                        if !kind.isPaid { XCTAssertEqual(a.cost, 0, "\(kind)") }
                        if a.canOpen, a.cost == 0 { XCTAssertGreaterThanOrEqual(stock, a.count, "\(kind) offers boxes it does not have") }
                    }
                }
            }
        }
    }

    func testScannedBoxOffersNoSecondOpening() {
        XCTAssertEqual(BoxStageModel(request: .scanned(paid)).again, .none)
    }
}

@MainActor
final class BoxOpeningEquipTests: XCTestCase {
    private func wearable() -> GoldCosmetic? {
        let owned: Set<String> = SeasonModel.shared.pass.owned
        return BoxRarity.allCases.flatMap { GoldCosmetics.boxPool($0, owned: owned) }
            .first { $0.item.kind.isEquippable && $0.item.fitsPlayerCard }
    }

    func testOpenedCosmeticIsKeptButNotEquipped() throws {
        let c: GoldCosmetic = try XCTUnwrap(wearable())
        let before: [String: String] = SeasonModel.shared.pass.equipped
        SeasonModel.shared.keep([BoxResult(rarity: c.rarity, content: .cosmetic(c.id), guaranteed: false)])
        XCTAssertTrue(SeasonModel.shared.pass.owned.contains(c.id))
        XCTAssertEqual(SeasonModel.shared.pass.equipped, before)
    }

    func testRevealingAPrizeEquipsNothing() throws {
        let c: GoldCosmetic = try XCTUnwrap(wearable())
        let before: [String: String] = SeasonModel.shared.pass.equipped
        let model = BoxStageModel(request: .open(.free, count: 1))
        model.reveal([BoxResult(rarity: c.rarity, content: .cosmetic(c.id), guaranteed: false)], completed: [])
        model.skip()
        XCTAssertEqual(SeasonModel.shared.pass.equipped, before)
    }

    func testWearablePrizeOffersEquipAndKeep() throws {
        let c: GoldCosmetic = try XCTUnwrap(wearable())
        XCTAssertEqual(BoxPrizeChoice.of(.wear(c.item), companies: 0), .equip)
    }

    func testGoldAndCashOfferNoEquip() {
        XCTAssertEqual(BoxPrizeChoice.of(RewardUse.of(.gold(10)), companies: 2), .keptOnly)
        XCTAssertEqual(BoxPrizeChoice.of(RewardUse.of(.cash("Cash prize")), companies: 2), .keptOnly)
    }

    func testCompanyItemWithoutACompanyIsOnlyKept() throws {
        let company: GoldCosmetic? = BoxRarity.allCases.flatMap { GoldCosmetics.boxPool($0, owned: []) }
            .first { $0.item.kind.isEquippable && !$0.item.fitsPlayerCard }
        guard let company else { throw XCTSkip("no company-only cosmetic in the box pool") }
        XCTAssertEqual(BoxPrizeChoice.of(.wear(company.item), companies: 0), .keptOnly)
        XCTAssertEqual(BoxPrizeChoice.of(.wear(company.item), companies: 1), .useOnCompany)
    }
}
