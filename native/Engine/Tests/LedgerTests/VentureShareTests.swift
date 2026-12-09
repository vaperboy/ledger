import XCTest
import GameCore
@testable import Ventures

final class VentureShareTests: XCTestCase {
    func testIssueDilutesAndPutsCashInTheVenture() {
        let venture = VentureFixture.founded()
        let outcome = unwrap(VentureShares.issue(venture: venture, investor: VentureFixture.cleo, shares: 25_000, pricePerShare: 1.2))
        XCTAssertEqual(outcome.venture.capTable.totalShares, 125_000)
        XCTAssertEqual(outcome.venture.cash, 70_000 + 30_000)
        XCTAssertEqual(outcome.venture.capTable.fraction(of: VentureFixture.anna), 0.48, accuracy: 1e-9)
        XCTAssertEqual(moneyMoves(outcome.effects), [VentureMove(from: VentureFixture.cleo, to: .venture(7), amount: 30_000, category: .shareIssue)])
    }

    func testPriceBandIsHalfToDoubleOfBookValuePerShare() {
        let venture = VentureFixture.founded()
        XCTAssertEqual(failure(VentureShares.issue(venture: venture, investor: VentureFixture.cleo, shares: 10, pricePerShare: 0.49)), .priceOutsideBand)
        XCTAssertEqual(failure(VentureShares.issue(venture: venture, investor: VentureFixture.cleo, shares: 10, pricePerShare: 2.01)), .priceOutsideBand)
        _ = unwrap(VentureShares.issue(venture: venture, investor: VentureFixture.cleo, shares: 10, pricePerShare: 0.5))
        _ = unwrap(VentureShares.issue(venture: venture, investor: VentureFixture.cleo, shares: 10, pricePerShare: 2))
        XCTAssertEqual(failure(VentureShares.transfer(venture: venture, seller: VentureFixture.anna, buyer: VentureFixture.cleo, shares: 10, pricePerShare: 0.01)), .priceOutsideBand)
    }

    func testListedVentureHasNoBand() {
        var venture = VentureFixture.founded()
        venture.listedOnExchange = true
        _ = unwrap(VentureShares.transfer(venture: venture, seller: VentureFixture.anna, buyer: VentureFixture.cleo, shares: 10, pricePerShare: 50))
        XCTAssertEqual(failure(VentureShares.transfer(venture: venture, seller: VentureFixture.anna, buyer: VentureFixture.cleo, shares: 10, pricePerShare: 0)), .priceOutsideBand)
    }

    func testTransferMovesSharesAndMoneyBetweenHoldersNotTheVenture() {
        let venture = VentureFixture.founded()
        let outcome = unwrap(VentureShares.transfer(venture: venture, seller: VentureFixture.anna, buyer: VentureFixture.cleo, shares: 10_000, pricePerShare: 1.5))
        XCTAssertEqual(outcome.venture.capTable.shares(of: VentureFixture.anna), 50_000)
        XCTAssertEqual(outcome.venture.capTable.shares(of: VentureFixture.cleo), 10_000)
        XCTAssertEqual(outcome.venture.cash, venture.cash)
        XCTAssertEqual(moneyMoves(outcome.effects), [VentureMove(from: VentureFixture.cleo, to: VentureFixture.anna, amount: 15_000, category: .sharePurchase)])
    }

    func testTransferGuards() {
        let venture = VentureFixture.founded()
        XCTAssertEqual(failure(VentureShares.transfer(venture: venture, seller: VentureFixture.cleo, buyer: VentureFixture.ben, shares: 1, pricePerShare: 1)), .notEnoughShares)
        XCTAssertEqual(failure(VentureShares.transfer(venture: venture, seller: VentureFixture.anna, buyer: VentureFixture.anna, shares: 1, pricePerShare: 1)), .selfDealing)
        XCTAssertEqual(failure(VentureShares.transfer(venture: venture, seller: VentureFixture.anna, buyer: VentureFixture.ben, shares: 0, pricePerShare: 1)), .invalidShares)
    }

    func testBandFollowsBookValueAfterLosses() {
        var venture = VentureFixture.founded()
        venture.cash = 0
        venture.holdings = []
        XCTAssertEqual(venture.priceAnchor, Venture.parValue)
    }
}
