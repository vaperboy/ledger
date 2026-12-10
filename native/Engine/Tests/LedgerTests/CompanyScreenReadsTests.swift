import XCTest
import GameCore
import Finance
import Businesses
import Simulation

final class CompanyScreenReadsTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 11)
        e.update { s, _, _ in Ledger.move(&s, 40_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else {
            XCTFail("start"); throw SetupFailure("no company")
        }
        return (e, id)
    }

    func testLoanPaymentMatchesWhatTheBankSets() throws {
        var (e, _) = try cafe()
        let preview = e.loanQuote(kind: "cons", amount: 2_000_000, termMonths: 24).monthlyPayment
        XCTAssertEqual(e.takeLoan(kind: "cons", amount: 2_000_000, termMonths: 24), .ok)
        let loan = try XCTUnwrap(e.state.loans.last)
        XCTAssertEqual(loan.monthlyPayment, preview, accuracy: 1)
        XCTAssertGreaterThan(e.loanQuote(kind: "cons", amount: 2_000_000, termMonths: 12).monthlyPayment, preview, "a shorter term costs more a month")
    }
}
