import XCTest
@testable import Events
import GameCore
import Finance
import Businesses
@testable import Simulation

final class PlaytestFixesTests: XCTestCase {
    func testSeveralNetWorthRungsInOneWeekAreOneMessage() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 11)
        e.update { s, data, ctx in
            Ledger.move(&s, 900_000_000, why: "Test funds")
            Trophies.check(&s, data: data, context: ctx)
        }
        let reached = Trophies.entries(e.state).filter { $0.reachedWeek != nil && $0.text.hasPrefix("Your net worth passed") }
        XCTAssertGreaterThan(reached.count, 3, "every rung is still recorded")
        let told = e.takeCelebrations().filter { $0.kind == "trophy" && $0.detail.hasPrefix("Your net worth passed") }
        XCTAssertEqual(told.count, 1, "but the player is told once")
        XCTAssertFalse(e.state.messages.contains { $0.from == "Trophy wall" }, "the celebration tells it, not a message")
    }

    func testBusinessLoanDecisionAgreesWithOffer() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds"); s.credit = 85 }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("could not start") }
        let most = e.loanOffer(kind: "cons", amount: 0).maximum
        XCTAssertGreaterThan(most, 0)
        let docs = LoanDocuments(fullName: "T", incomeProof: .payslips)
        let r = e.applyForLoan(kind: "cons", amount: most, termMonths: 36, documents: docs, agreed: true)
        guard case .approved = r else { return XCTFail("offered \(most) but \(r)") }
    }

    func testNobodyIsBrokeWhileHoldingMoneyForAFirstCompany() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 1)
        for _ in 0..<(3 * 7 + 2) { e.nextDay() }
        XCTAssertFalse(e.state.isGameOver, "three weeks without a company but with start-up money is not game over")
    }
}
