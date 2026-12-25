import XCTest
import GameCore
import Countries
import Finance
@testable import Simulation

final class LoanWordsTests: XCTestCase {
    private func game() throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        e.update { s, _, _ in Ledger.move(&s, 50_000_000, why: "Test funds"); s.credit = 55 }
        return e
    }

    func testTheAgreementIsInPlainWordsSpokenToYou() throws {
        let e = try game()
        let clauses = e.loanAgreement(kind: "cons", amount: 100_000, termMonths: 36)
        let text = clauses.map { "\($0.title) \($0.body)" }.joined(separator: " ")
        for hard in ["A player", "disbursal", "central bank rate plus", "Arrangement fee of"] {
            XCTAssertFalse(text.localizedCaseInsensitiveContains(hard), hard)
        }
        XCTAssertTrue(try XCTUnwrap(clauses.first { $0.title.hasPrefix("5.") }).body.contains("you"))
    }

    func testTheShownFeeAndPayOutAddUpToTheShownLoan() throws {
        let e = try game()
        let a = e.loanAssessment(kind: "cons")
        XCTAssertTrue(a.approved)
        let rate = e.context.currency(e.state.homeCountryCode, e.state).rate
        XCTAssertNotEqual(rate, 1)
        for share in [0.25, 0.5, 0.75, 1] {
            let amount = e.loanShare(share, of: a)
            let q = e.loanApplicationQuote(kind: "cons", amount: amount, termMonths: 36)
            XCTAssertNil(q.refusal)
            XCTAssertEqual((q.fee / rate).rounded() + (q.disbursal / rate).rounded(), (amount / rate).rounded(), "share \(share)")
            XCTAssertEqual(q.fee / rate, (q.fee / rate).rounded(), accuracy: 0.000001)
        }
    }
}
