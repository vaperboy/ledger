import XCTest
import Countries
import Simulation
@testable import Ledger

final class StoreNumbersTests: XCTestCase {
    private let smallest: Decimal = Decimal(string: "1.99")!

    func testExtraGoldIsMeasuredAgainstTheSmallestPack() {
        XCTAssertEqual(GoldCompare.extraPercent(gold: 260, price: Decimal(string: "19.99")!, baseGold: 20, basePrice: smallest), 29)
        XCTAssertEqual(GoldCompare.extraPercent(gold: 55, price: Decimal(string: "4.99")!, baseGold: 20, basePrice: smallest), 9)
        XCTAssertEqual(GoldCompare.extraPercent(gold: 40, price: 2, baseGold: 10, basePrice: 1), 100)
    }

    func testNoClaimWhenAPackIsNotBetterOrAPriceIsMissing() {
        XCTAssertNil(GoldCompare.extraPercent(gold: 20, price: smallest, baseGold: 20, basePrice: smallest))
        XCTAssertNil(GoldCompare.extraPercent(gold: 30, price: 4, baseGold: 20, basePrice: 2))
        XCTAssertNil(GoldCompare.extraPercent(gold: 260, price: 0, baseGold: 20, basePrice: smallest))
        XCTAssertNil(GoldCompare.extraPercent(gold: 260, price: 10, baseGold: 0, basePrice: smallest))
    }

    func testEveryPackClaimNeverExceedsTheRealRatio() throws {
        let base: GoldPack = try XCTUnwrap(GoldStore.packs.min { $0.gold < $1.gold })
        let basePrice: Decimal = Decimal(base.priceCents) / 100
        for pack in GoldStore.packs {
            let price: Decimal = Decimal(pack.priceCents) / 100
            let real: Double = (Double(pack.gold) / Double(pack.priceCents)) / (Double(base.gold) / Double(base.priceCents)) * 100 - 100
            let claim: Int = GoldCompare.extraPercent(gold: pack.gold, price: price, baseGold: base.gold, basePrice: basePrice) ?? 0
            XCTAssertLessThanOrEqual(Double(claim), real + 0.001, pack.id)
            XCTAssertGreaterThan(Double(claim), real - 1.001, pack.id)
        }
    }

    func testChancesAreShownForEveryEventAndTier() {
        XCTAssertFalse(EventBoxes.sets.isEmpty)
        for set in EventBoxes.sets {
            XCTAssertEqual(set.boxes.count, 3, set.id)
            for box in set.boxes {
                assertChances(box.kind, "\(set.id) \(box.kind.rawValue)")
            }
        }
    }

    func testChancesAreShownForEveryEverydayBox() {
        for kind in [BoxKind.cabinet, .grand, .elite, .cardBasic, .cardPremium, .cardElite] {
            assertChances(kind, kind.rawValue)
        }
    }

    private func assertChances(_ kind: BoxKind, _ label: String) {
        let line: String = StoreOdds.line(kind)
        var total: Double = 0
        for rarity in BoxRarity.allCases {
            let weight: Int = BoxOdds.rows(kind).filter { $0.rarity == rarity }.reduce(0) { $0 + $1.weight }
            let percent: Double = Double(weight) / 100
            total += percent
            let name: String = rarity.title
            if weight == 0 {
                XCTAssertFalse(line.contains(name), label)
            } else {
                XCTAssertTrue(line.contains(name + " " + StoreOdds.percentText(percent)), label + ": " + line)
            }
        }
        XCTAssertEqual(total, 100, accuracy: 0.001, label)
    }

    func testPartPercentagesAreNotRoundedAway() {
        XCTAssertEqual(StoreOdds.percentText(15), Figures.percentPoints(15, decimals: 0))
        XCTAssertEqual(StoreOdds.percentText(0.5), Figures.percentPoints(0.5, decimals: 2))
    }
}
