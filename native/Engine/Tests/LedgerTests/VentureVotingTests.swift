import XCTest
import GameCore
@testable import Ventures

final class VentureVotingTests: XCTestCase {
    func threeHolders() -> Venture {
        let founded = unwrap(VentureShares.issue(venture: VentureFixture.founded(), investor: VentureFixture.cleo, shares: 25_000, pricePerShare: 1))
        return founded.venture
    }

    func testBoardIsLargestHolderUnlessDirectorChosen() {
        var venture = threeHolders()
        XCTAssertEqual(venture.board, VentureFixture.anna)
        venture.director = VentureFixture.cleo
        XCTAssertEqual(venture.board, VentureFixture.cleo)
        venture.director = OwnerRef.player("gone")
        XCTAssertEqual(venture.board, VentureFixture.anna)
    }

    func testOnlyBoardProposesDividends() {
        let venture = threeHolders()
        XCTAssertEqual(failure(VentureDividends.propose(venture: venture, by: VentureFixture.ben, amount: 100)), .notTheBoard)
        XCTAssertEqual(failure(VentureDividends.propose(venture: venture, by: .player("stranger"), amount: 100)), .notAHolder)
        XCTAssertEqual(failure(VentureDividends.propose(venture: venture, by: VentureFixture.anna, amount: 0)), .invalidAmount)
    }

    func testDividendNeedsMoreThanHalfOfShares() {
        var venture = unwrap(VentureDividends.propose(venture: threeHolders(), by: VentureFixture.anna, amount: 10_000)).venture
        XCTAssertEqual(venture.proposals[0].state(in: venture.capTable), .open)
        XCTAssertEqual(failure(VentureDecisions.execute(venture: venture, proposalID: 1)), .proposalNotApproved)
        venture = unwrap(VentureVoting.vote(venture: venture, proposalID: 1, voter: VentureFixture.cleo, approve: true)).venture
        XCTAssertEqual(venture.proposals[0].tally(in: venture.capTable).yesShares, 60_000 + 25_000)
        XCTAssertEqual(venture.proposals[0].state(in: venture.capTable), .approved)
    }

    func testExactHalfIsNotAMajority() {
        var venture = unwrap(VentureShares.transfer(venture: VentureFixture.founded(), seller: VentureFixture.anna, buyer: VentureFixture.ben, shares: 10_000, pricePerShare: 1)).venture
        XCTAssertEqual(venture.capTable.shares(of: VentureFixture.anna), 50_000)
        venture = unwrap(VentureDividends.propose(venture: venture, by: VentureFixture.anna, amount: 100)).venture
        XCTAssertEqual(venture.proposals[0].state(in: venture.capTable), .open)
        venture = unwrap(VentureVoting.vote(venture: venture, proposalID: 1, voter: VentureFixture.ben, approve: false)).venture
        XCTAssertEqual(venture.proposals[0].state(in: venture.capTable), .rejected)
    }

    func testPayoutIsProRataAndCashStaysNonNegative() {
        var venture = unwrap(VentureDividends.propose(venture: threeHolders(), by: VentureFixture.anna, amount: 10_000)).venture
        venture = unwrap(VentureVoting.vote(venture: venture, proposalID: 1, voter: VentureFixture.cleo, approve: true)).venture
        let outcome = unwrap(VentureDecisions.execute(venture: venture, proposalID: 1))
        let moves = moneyMoves(outcome.effects)
        XCTAssertEqual(moves.map(\.amount).reduce(0, +), 10_000, accuracy: 1e-9)
        XCTAssertEqual(moves.first { $0.to == VentureFixture.anna }?.amount, 4_800)
        XCTAssertEqual(moves.first { $0.to == VentureFixture.ben }?.amount, 3_200)
        XCTAssertEqual(moves.first { $0.to == VentureFixture.cleo }?.amount, 2_000)
        XCTAssertTrue(moves.allSatisfy { $0.category == .dividend && $0.from == .venture(7) })
        XCTAssertEqual(outcome.venture.cash, venture.cash - 10_000, accuracy: 1e-9)
        XCTAssertEqual(failure(VentureDecisions.execute(venture: outcome.venture, proposalID: 1)), .proposalAlreadyExecuted)
    }

    func testDividendLargerThanCashIsRefused() {
        var venture = unwrap(VentureDividends.propose(venture: VentureFixture.founded(), by: VentureFixture.anna, amount: 999_999)).venture
        venture = unwrap(VentureVoting.vote(venture: venture, proposalID: 1, voter: VentureFixture.ben, approve: true)).venture
        XCTAssertEqual(failure(VentureDecisions.execute(venture: venture, proposalID: 1)), .insufficientCash)
    }

    func testVotingRules() {
        var venture = unwrap(VentureDividends.propose(venture: threeHolders(), by: VentureFixture.anna, amount: 100)).venture
        XCTAssertEqual(failure(VentureVoting.vote(venture: venture, proposalID: 1, voter: VentureFixture.anna, approve: true)), .alreadyVoted)
        XCTAssertEqual(failure(VentureVoting.vote(venture: venture, proposalID: 1, voter: .player("stranger"), approve: true)), .notAHolder)
        XCTAssertEqual(failure(VentureVoting.vote(venture: venture, proposalID: 99, voter: VentureFixture.ben, approve: true)), .unknownProposal)
        venture = unwrap(VentureVoting.vote(venture: venture, proposalID: 1, voter: VentureFixture.ben, approve: true)).venture
        XCTAssertEqual(venture.proposals[0].yes.count, 2)
    }

    func testSoleHolderApprovesInstantly() {
        let founded = unwrap(VentureFounding.found(id: VentureFixture.id, name: "Solo", homeCountry: "NO", week: 1, contributions: [VentureContribution(owner: VentureFixture.anna, cash: 100)])).venture
        let proposed = unwrap(VentureDividends.propose(venture: founded, by: VentureFixture.anna, amount: 40))
        XCTAssertTrue(proposed.effects.contains(.notice(VentureNotice(recipient: VentureFixture.anna, venture: VentureFixture.id, kind: .proposalApproved))))
        XCTAssertEqual(unwrap(VentureDecisions.execute(venture: proposed.venture, proposalID: 1)).venture.cash, 60)
    }

    func testHoldersChooseDirectorByMajority() {
        var venture = threeHolders()
        venture = unwrap(VentureVoting.propose(venture: venture, by: VentureFixture.ben, decision: .chooseDirector(VentureFixture.ben))).venture
        XCTAssertEqual(failure(VentureDecisions.execute(venture: venture, proposalID: 1)), .proposalNotApproved)
        venture = unwrap(VentureVoting.vote(venture: venture, proposalID: 1, voter: VentureFixture.anna, approve: true)).venture
        venture = unwrap(VentureDecisions.execute(venture: venture, proposalID: 1)).venture
        XCTAssertEqual(venture.board, VentureFixture.ben)
        XCTAssertEqual(failure(VentureDividends.propose(venture: venture, by: VentureFixture.anna, amount: 5)), .notTheBoard)
    }
}
