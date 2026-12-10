import XCTest
import GameCore
import Countries
import Finance
import Simulation

final class LoanChatFlowTests: XCTestCase {
    private func halfOfMaximum(_ a: LoanAssessment) -> Double {
        let unit = max(1, (a.maximum / 100).rounded())
        return min(a.maximum, max(a.minimum, (a.maximum * 0.5 / unit).rounded() * unit))
    }

    func testNewPlayerCanTakeHalfTheOfferedMaximumThroughTheChatSteps() throws {
        for code in ["UK", "US", "NO"] {
            var e = try GameEngine.newTestGame(countryCode: code, playerName: "Tester", seed: 21)
            let assessment = e.loanAssessment(kind: "cons")
            XCTAssertTrue(assessment.approved, "\(code): \(assessment.refusal ?? "")")
            let amount = halfOfMaximum(assessment)
            let quote = e.loanApplicationQuote(kind: "cons", amount: amount, termMonths: assessment.defaultTermMonths)
            XCTAssertNil(quote.refusal, "\(code): \(quote.refusal ?? "")")
            let before = e.state.cash
            let loansBefore = e.state.loans.count
            let outcome = e.applyForLoan(kind: "cons", amount: amount, termMonths: assessment.defaultTermMonths,
                                         documents: LoanDocuments(fullName: e.state.player.name, incomeProof: .bankStatements), agreed: true)
            guard case .approved(_, let fee, let disbursed) = outcome else { return XCTFail("\(code): \(outcome)") }
            XCTAssertEqual(e.state.cash - before, disbursed, accuracy: 1)
            XCTAssertEqual(disbursed, amount - fee, accuracy: 0.5)
            XCTAssertEqual(e.state.loans.count, loansBefore + 1)
        }
    }

    func testPlayerWhoLetDaysPassCanStillTakeTheOffer() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Oliver Wilson", seed: 7)
        for _ in 0..<45 { _ = e.nextDay() }
        let assessment = e.loanAssessment(kind: "cons")
        XCTAssertTrue(assessment.approved, assessment.refusal ?? "")
        let amount = halfOfMaximum(assessment)
        let outcome = e.applyForLoan(kind: "cons", amount: amount, termMonths: assessment.defaultTermMonths,
                                     documents: LoanDocuments(fullName: "Oliver Wilson", incomeProof: .bankStatements), agreed: true)
        guard case .approved = outcome else { return XCTFail("\(outcome)") }
    }

    func testShowcasePlayerCanTakeHalfTheOfferedMaximum() throws {
        var e = try GameEngine.showcase(wealthy: true, board: true, extraTrades: ["factory"])
        let assessment = e.loanAssessment(kind: "cons")
        XCTAssertTrue(assessment.approved, assessment.refusal ?? "")
        let amount = halfOfMaximum(assessment)
        let outcome = e.applyForLoan(kind: "cons", amount: amount, termMonths: assessment.defaultTermMonths,
                                     documents: LoanDocuments(fullName: e.state.player.name, incomeProof: .bankStatements), agreed: true)
        guard case .approved = outcome else { return XCTFail("\(outcome) max \(assessment.maximum) amount \(amount) minimum \(assessment.minimum)") }
    }

    func testRefusalNamesItsReason() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 21)
        let a = e.loanAssessment(kind: "cons")
        let outcome = e.applyForLoan(kind: "cons", amount: a.maximum * 10, termMonths: 36,
                                     documents: LoanDocuments(fullName: "Tester", incomeProof: .payslips), agreed: true)
        guard case .refused(let why) = outcome else { return XCTFail("expected refusal") }
        XCTAssertFalse(why.isEmpty)
    }
}
