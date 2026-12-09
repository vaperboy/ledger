import XCTest
import GameCore
@testable import Ventures

final class VentureWindingUpTests: XCTestCase {
    func windingUp() -> Venture {
        var venture = unwrap(VentureVoting.propose(venture: VentureFixture.founded(), by: VentureFixture.anna, decision: .windUp)).venture
        venture = unwrap(VentureVoting.vote(venture: venture, proposalID: 1, voter: VentureFixture.ben, approve: true)).venture
        return unwrap(VentureDecisions.execute(venture: venture, proposalID: 1)).venture
    }

    func testWindUpNeedsAVoteAndFreezesTrading() {
        XCTAssertEqual(windingUp().status, .windingUp)
        XCTAssertEqual(failure(VentureShares.issue(venture: windingUp(), investor: VentureFixture.cleo, shares: 1, pricePerShare: 1)), .notActive)
        XCTAssertEqual(failure(VentureWindUp.settle(venture: VentureFixture.founded(), sales: [], inKind: [])), .notWindingUp)
    }

    func testSaleDebtsAndProRataDistribution() {
        var venture = windingUp()
        venture.debts = 10_000
        let outcome = unwrap(VentureWindUp.settle(venture: venture, sales: [VentureAssetSale(asset: VentureFixture.building, buyer: VentureFixture.cleo, price: 40_000)], inKind: []))
        let moves = moneyMoves(outcome.effects)
        XCTAssertEqual(moves.first { $0.category == .debtPayment }?.amount, 10_000)
        XCTAssertEqual(moves.first { $0.to == VentureFixture.anna }?.amount, 60_000)
        XCTAssertEqual(moves.first { $0.to == VentureFixture.ben }?.amount, 40_000)
        XCTAssertEqual(outcome.venture.cash, 0)
        XCTAssertEqual(outcome.venture.status, .closed)
        XCTAssertTrue(outcome.venture.holdings.isEmpty)
    }

    func testInKindAssetIsNettedAgainstTheHoldersCashShare() {
        let venture = windingUp()
        let outcome = unwrap(VentureWindUp.settle(venture: venture, sales: [], inKind: [VentureInKindAssignment(asset: VentureFixture.building, to: VentureFixture.ben, value: 30_000)]))
        let moves = moneyMoves(outcome.effects)
        XCTAssertEqual(moves.first { $0.to == VentureFixture.anna }?.amount, 60_000)
        XCTAssertEqual(moves.first { $0.to == VentureFixture.ben }?.amount, 10_000)
        XCTAssertTrue(outcome.effects.contains(.assetsTransferred(VentureAssetTransfer(assets: [VentureFixture.building], from: .venture(7), to: VentureFixture.ben))))
    }

    func testHolderWhoTakesMoreThanTheirShareTopsUp() {
        let venture = windingUp()
        let outcome = unwrap(VentureWindUp.settle(venture: venture, sales: [], inKind: [VentureInKindAssignment(asset: VentureFixture.building, to: VentureFixture.ben, value: 60_000)]))
        let moves = moneyMoves(outcome.effects)
        XCTAssertEqual(moves.first { $0.from == VentureFixture.ben }?.amount, 8_000)
        XCTAssertEqual(moves.first { $0.to == VentureFixture.anna }?.amount, 78_000)
        let received = moves.filter { $0.to == .venture(7) }.reduce(0) { $0 + $1.amount }
        let paid = moves.filter { $0.from == .venture(7) }.reduce(0) { $0 + $1.amount }
        XCTAssertEqual(paid - received, venture.cash, accuracy: 1e-9)
    }

    func testDebtsBeyondAssetsLeaveNothingForHolders() {
        var venture = windingUp()
        venture.debts = 500_000
        let outcome = unwrap(VentureWindUp.settle(venture: venture, sales: [VentureAssetSale(asset: VentureFixture.building, buyer: VentureFixture.cleo, price: 30_000)], inKind: []))
        XCTAssertEqual(moneyMoves(outcome.effects).filter { $0.category == .windUpPayout }.count, 0)
        XCTAssertEqual(moneyMoves(outcome.effects).first { $0.category == .debtPayment }?.amount, 100_000)
        XCTAssertEqual(outcome.venture.debts, 400_000)
        XCTAssertTrue(outcome.effects.contains(.notice(VentureNotice(recipient: VentureFixture.anna, venture: VentureFixture.id, kind: .debtsUnpaid, amount: 400_000))))
    }

    func testEveryAssetMustBeSoldOrAssignedOnce() {
        let venture = windingUp()
        XCTAssertEqual(failure(VentureWindUp.settle(venture: venture, sales: [], inKind: [])), .assetsNotAccountedFor)
        let sale = VentureAssetSale(asset: VentureFixture.building, buyer: VentureFixture.cleo, price: 1)
        XCTAssertEqual(failure(VentureWindUp.settle(venture: venture, sales: [sale, sale], inKind: [])), .duplicateSettlementAsset)
    }
}
