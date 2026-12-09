import XCTest
import GameCore
@testable import Ventures

final class VentureTaxValuationTests: XCTestCase {
    func testYearlyTaxUsesCallerRatesAndPaysFromVentureCash() {
        let rule = VentureIncomeTax(flatRate: 0.22)
        let outcome = unwrap(VentureTax.settleYear(venture: VentureFixture.founded(), yearlyProfit: 10_000, rule: rule))
        XCTAssertEqual(outcome.venture.cash, 70_000 - 2_200, accuracy: 1e-9)
        XCTAssertEqual(moneyMoves(outcome.effects), [VentureMove(from: .venture(7), to: nil, amount: 2_200, category: .incomeTax)])
    }

    func testBracketsAreProgressive() {
        let rule = VentureIncomeTax(brackets: [.init(upTo: 10_000, rate: 0.1), .init(upTo: 50_000, rate: 0.3), .init(upTo: nil, rate: 0.5)])
        XCTAssertEqual(rule.taxOnProfit(5_000), 500, accuracy: 1e-9)
        XCTAssertEqual(rule.taxOnProfit(60_000), 1_000 + 12_000 + 5_000, accuracy: 1e-9)
        XCTAssertEqual(rule.taxOnProfit(-5), 0)
    }

    func testLossesCarryForwardAndShieldNextYear() {
        let rule = VentureIncomeTax(flatRate: 0.2)
        var venture = unwrap(VentureTax.settleYear(venture: VentureFixture.founded(), yearlyProfit: -6_000, rule: rule)).venture
        XCTAssertEqual(venture.lossCarriedForward, 6_000)
        XCTAssertEqual(venture.cash, 70_000)
        let next = unwrap(VentureTax.settleYear(venture: venture, yearlyProfit: 16_000, rule: rule))
        venture = next.venture
        XCTAssertEqual(venture.lossCarriedForward, 0)
        XCTAssertEqual(venture.cash, 70_000 - 2_000, accuracy: 1e-9)
    }

    func testTaxBeyondCashBecomesArrearsNeverNegativeCash() {
        var venture = VentureFixture.founded()
        venture.cash = 100
        let outcome = unwrap(VentureTax.settleYear(venture: venture, yearlyProfit: 10_000, rule: VentureIncomeTax(flatRate: 0.5)))
        XCTAssertEqual(outcome.venture.cash, 0)
        XCTAssertEqual(outcome.venture.debts, 4_900, accuracy: 1e-9)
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
