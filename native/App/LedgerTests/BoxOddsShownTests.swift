import XCTest
import Simulation
@testable import Ledger

@MainActor
final class BoxOddsShownTests: XCTestCase {
    private var boxes: [BoxKind] { BoxKind.allCases.filter { (k: BoxKind) -> Bool in !BoxOdds.rows(k).isEmpty } }

    func testOnlyWinnableRaritiesAreShownAndTheyMatchTheDropTable() {
        for kind in boxes {
            let shown = StoreOdds.shares(kind)
            XCTAssertEqual(shown.reduce(0) { $0 + $1.percent }, 100, accuracy: 0.0001, "\(kind.rawValue) adds up")
            for rarity in BoxRarity.allCases {
                let weight: Int = BoxOdds.rows(kind).filter { $0.rarity == rarity }.reduce(0) { $0 + $1.weight }
                let line = shown.first { $0.rarity == rarity }
                XCTAssertEqual(line == nil, weight == 0, "\(kind.rawValue) \(rarity.rawValue) is shown only if it can drop")
                XCTAssertEqual(line?.percent ?? 0, Double(weight) * 100 / Double(BoxOdds.totalWeight), accuracy: 0.0001, "\(kind.rawValue) \(rarity.rawValue)")
            }
        }
    }

    func testPrizeLinesHaveNoZeroChanceAndAddUp() {
        for kind in boxes {
            let lines = StoreOdds.prizes(kind)
            XCTAssertTrue(lines.allSatisfy { $0.percent > 0 }, kind.rawValue)
            XCTAssertEqual(lines.reduce(0) { $0 + $1.percent }, 100, accuracy: 0.0001, kind.rawValue)
        }
    }

    func testOpeningNeverGivesARarityThatIsNotShown() {
        for kind in boxes {
            let shown: Set<BoxRarity> = Set(StoreOdds.shares(kind).map { $0.rarity })
            for n in 0..<300 {
                let out = BoxOdds.open(kind, pity: BoxPity(), ownedCosmetics: [], seed: "shown-\(n)")
                XCTAssertTrue(shown.contains(out.result.rarity), "\(kind.rawValue) gave \(out.result.rarity.rawValue)")
            }
        }
    }
}
