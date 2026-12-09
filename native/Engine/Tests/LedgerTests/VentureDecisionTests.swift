import XCTest
import GameCore
@testable import Ventures

final class VentureDecisionTests: XCTestCase {
    func approved(_ decision: VentureDecision, in venture: Venture) -> Venture {
        var updated = unwrap(VentureVoting.propose(venture: venture, by: VentureFixture.anna, decision: decision)).venture
        let id = updated.nextProposalID - 1
        updated = unwrap(VentureVoting.vote(venture: updated, proposalID: id, voter: VentureFixture.ben, approve: true)).venture
        return updated
    }

    func testSellBuildingNeedsVoteThenMovesAssetAndCash() {
        let venture = VentureFixture.founded()
        let proposed = unwrap(VentureVoting.propose(venture: venture, by: VentureFixture.ben, decision: .sellAsset(asset: VentureFixture.building, buyer: VentureFixture.cleo, price: 45_000))).venture
        XCTAssertEqual(failure(VentureDecisions.execute(venture: proposed, proposalID: 1)), .proposalNotApproved)
        let ready = unwrap(VentureVoting.vote(venture: proposed, proposalID: 1, voter: VentureFixture.anna, approve: true)).venture
        let outcome = unwrap(VentureDecisions.execute(venture: ready, proposalID: 1))
        XCTAssertNil(outcome.venture.holding(VentureFixture.building))
        XCTAssertEqual(outcome.venture.cash, 115_000)
        XCTAssertTrue(outcome.effects.contains(.assetsTransferred(VentureAssetTransfer(assets: [VentureFixture.building], from: .venture(7), to: VentureFixture.cleo))))
        XCTAssertEqual(moneyMoves(outcome.effects), [VentureMove(from: VentureFixture.cleo, to: .venture(7), amount: 45_000, category: .assetSale)])
    }

    func testSellingAnAssetTheVentureDoesNotOwnIsRefused() {
        XCTAssertEqual(failure(VentureVoting.propose(venture: VentureFixture.founded(), by: VentureFixture.anna, decision: .sellAsset(asset: VentureFixture.machine, buyer: VentureFixture.cleo, price: 1))), .unknownAsset)
    }

    func testLoanAddsCashAndDebtAndRepayReducesBoth() {
        let ready = approved(.takeLoan(amount: 20_000), in: VentureFixture.founded())
        let drawn = unwrap(VentureDecisions.execute(venture: ready, proposalID: 1)).venture
        XCTAssertEqual(drawn.cash, 90_000)
        XCTAssertEqual(drawn.debts, 20_000)
        XCTAssertEqual(drawn.bookValue, 100_000)
        let repaid = unwrap(VentureLoans.repay(venture: drawn, amount: 5_000)).venture
        XCTAssertEqual(repaid.cash, 85_000)
        XCTAssertEqual(repaid.debts, 15_000)
        XCTAssertEqual(failure(VentureLoans.repay(venture: repaid, amount: 16_000)), .invalidAmount)
        XCTAssertEqual(failure(VentureLoans.repay(venture: repaid, amount: 0)), .invalidAmount)
    }

    func testBusinessMovedInIssuesSharesAtBookValueAndMovesContracts() {
        let business = VentureBusiness(id: 4, assets: [VentureAsset(ref: VentureFixture.machine, bookValue: 20_000), VentureAsset(ref: VentureFixture.contract, bookValue: 0)])
        let ready = approved(.moveBusinessIn(business: business, from: VentureFixture.cleo), in: VentureFixture.founded())
        let outcome = unwrap(VentureDecisions.execute(venture: ready, proposalID: 1))
        XCTAssertEqual(outcome.venture.capTable.shares(of: VentureFixture.cleo), 20_000)
        XCTAssertEqual(outcome.venture.business(4).count, 2)
        XCTAssertTrue(outcome.effects.contains(.assetsTransferred(VentureAssetTransfer(assets: [VentureFixture.machine, VentureFixture.contract], from: VentureFixture.cleo, to: .venture(7)))))
    }

    func testBusinessTakenBackOutReturnsAssetsForAPrice() {
        let business = VentureBusiness(id: 4, assets: [VentureAsset(ref: VentureFixture.machine, bookValue: 20_000)])
        var venture = unwrap(VentureDecisions.execute(venture: approved(.moveBusinessIn(business: business, from: VentureFixture.cleo), in: VentureFixture.founded()), proposalID: 1)).venture
        venture = approved(.moveBusinessOut(businessID: 4, to: VentureFixture.cleo, price: 18_000), in: venture)
        let outcome = unwrap(VentureDecisions.execute(venture: venture, proposalID: 2))
        XCTAssertTrue(outcome.venture.business(4).isEmpty)
        XCTAssertEqual(outcome.venture.cash, venture.cash + 18_000)
        XCTAssertTrue(outcome.effects.contains(.assetsTransferred(VentureAssetTransfer(assets: [VentureFixture.machine], from: .venture(7), to: VentureFixture.cleo))))
    }

    func testBusinessMoveGuards() {
        let venture = VentureFixture.founded()
        XCTAssertEqual(failure(VentureVoting.propose(venture: venture, by: VentureFixture.anna, decision: .moveBusinessOut(businessID: 1, to: VentureFixture.anna, price: 0))), .unknownBusiness)
        XCTAssertEqual(failure(VentureVoting.propose(venture: venture, by: VentureFixture.anna, decision: .moveBusinessIn(business: VentureBusiness(id: 1, assets: []), from: VentureFixture.cleo))), .invalidAmount)
        XCTAssertEqual(failure(VentureVoting.propose(venture: venture, by: .player("stranger"), decision: .takeLoan(amount: 5))), .notAHolder)
    }
}
