import XCTest
import GameCore
@testable import Ventures

final class VentureTaxValuationTests: XCTestCase {

    func testBracketsAreProgressive() {
        let rule = VentureIncomeTax(brackets: [.init(upTo: 10_000, rate: 0.1), .init(upTo: 50_000, rate: 0.3), .init(upTo: nil, rate: 0.5)])
        XCTAssertEqual(rule.taxOnProfit(5_000), 500, accuracy: 1e-9)
        XCTAssertEqual(rule.taxOnProfit(60_000), 1_000 + 12_000 + 5_000, accuracy: 1e-9)
        XCTAssertEqual(rule.taxOnProfit(-5), 0)
    }

    func testValuePerShareUsesMarketValuesCashAndDebts() {
        var venture = VentureFixture.founded()
        venture.debts = 10_000
        let market = [VentureFixture.building: 80_000.0]
        XCTAssertEqual(VentureValuation.netAssetValue(venture: venture, marketValues: market), 70_000 + 80_000 - 10_000)
        XCTAssertEqual(VentureValuation.valuePerShare(venture: venture, marketValues: market), 1.4, accuracy: 1e-9)
        XCTAssertEqual(VentureValuation.stakeValue(venture: venture, owner: VentureFixture.anna, marketValues: market), 84_000, accuracy: 1e-6)
        XCTAssertEqual(VentureValuation.valuePerShare(venture: venture, marketValues: [:]), 0.9, accuracy: 1e-9)
    }

    func testValueNeverNegativeForHolders() {
        var venture = VentureFixture.founded()
        venture.debts = 500_000
        XCTAssertEqual(VentureValuation.valuePerShare(venture: venture, marketValues: [:]), 0)
    }
}
