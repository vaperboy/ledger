import XCTest
import GameCore
import Countries
import Finance
import Simulation
@testable import Ledger

@MainActor
final class LoanApplyCardsTests: XCTestCase {
    func testTheCardsShowTheAmountTheBankBooksInTheHomeCurrency() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        e.update { s, _, _ in Payments.playerReceives(&s, 50_000_000, label: "Test funds"); s.credit = 85 }
        let cur: Currency = e.homeCurrency
        let a: LoanAssessment = e.loanAssessment(kind: "cons", companyID: nil)
        XCTAssertTrue(a.approved, a.refusal ?? "")
        XCTAssertNotEqual(cur.rate, 1)
        let talk: MBTalk = MBTalkRouter.loanApplication(LoanApplyState(assessment: a, currency: cur))
        let maximum: MBChatOffer = try XCTUnwrap(talk.messages.compactMap { (m: MBChatMessage) -> MBChatOffer? in m.offer }.first)
        XCTAssertEqual(maximum.amount, a.maximum / cur.rate, accuracy: 0.01)
        let half: Double = (a.maximum * 0.5).rounded()
        let track: MBPayTrackModel = MBTalkRouter.loanAmountTrack(a, amount: half, cur)
        XCTAssertEqual(track.theirAsk, maximum.amount, accuracy: 0.01)
        XCTAssertEqual(track.yourOffer * 2, track.theirAsk, accuracy: 1)
        let q: LoanApplicationQuote = e.loanApplicationQuote(kind: "cons", amount: half, termMonths: a.defaultTermMonths, companyID: nil)
        XCTAssertNil(q.refusal)
        let agreement: MBChatOffer = MBTalkRouter.loanAgreementCard(q, cur)
        XCTAssertEqual(agreement.amount * 2, maximum.amount, accuracy: 1)
        let outcome: LoanApplicationOutcome = e.applyForLoan(kind: "cons", amount: half, termMonths: q.termMonths, companyID: nil,
                                                             documents: LoanDocuments(fullName: "Tester", incomeProof: .payslips), agreed: true)
        guard case .approved(let loanID, _, _) = outcome else { return XCTFail("\(outcome)") }
        let loan: Loan = try XCTUnwrap(e.state.loans.first { (l: Loan) -> Bool in l.id == loanID })
        XCTAssertEqual(loan.balance, q.amount, accuracy: 0.5)
        XCTAssertEqual(loan.balance / cur.rate, agreement.amount, accuracy: 0.01)
    }
}
