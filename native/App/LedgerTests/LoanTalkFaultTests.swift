import XCTest
import GameCore
import Countries
import Finance
import Simulation
@testable import Ledger

@MainActor
final class LoanTalkFaultTests: XCTestCase {
    private func world() throws -> (GameEngine, LoanAssessment) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        e.update { s, _, _ in Payments.playerReceives(&s, 50_000_000, label: "Test funds"); s.credit = 55 }
        let a: LoanAssessment = e.loanAssessment(kind: "cons")
        XCTAssertTrue(a.approved, a.refusal ?? "")
        return (e, a)
    }

    private func offer(_ e: GameEngine, _ a: LoanAssessment) throws -> MBChatOffer {
        let talk: MBTalk = MBTalkRouter.loanApplication(LoanApplyState(assessment: a, currency: e.homeCurrency))
        return try XCTUnwrap(talk.messages.compactMap { (m: MBChatMessage) -> MBChatOffer? in m.offer }.first)
    }

    func testTheMonthlyFigureSaysOverHowManyMonths() throws {
        let (e, a) = try world()
        let row = try XCTUnwrap(try offer(e, a).details.first { $0.label.hasPrefix("Each month") })
        XCTAssertTrue(row.label.contains("\(a.defaultTermMonths) months"), row.label)
        let example = try XCTUnwrap(a.examplesAtMaximum.first { $0.termMonths == a.defaultTermMonths })
        XCTAssertEqual(row.value, e.homeCurrency.amount(example.monthlyPayment))
    }

    func testThePrintedFeeRateIsTheRateCharged() throws {
        let (e, a) = try world()
        let row = try XCTUnwrap(try offer(e, a).details.first { $0.label == "Arrangement fee" })
        XCTAssertEqual(row.value, Figures.percent(a.feeRate, decimals: 3))
        XCTAssertNotEqual(row.value, Figures.percent(a.feeRate, decimals: 2))
    }

    func testTheSuggestedAmountIsOneOfFourChoices() throws {
        let (e, a) = try world()
        let term: TalkTerm = MBTalkRouter.loanAmountTerm(e, a, amount: e.loanShare(0.5, of: a))
        XCTAssertEqual(term.choices.count, 4)
        XCTAssertEqual(term.selectedID, "pct.50")
        let wanted: TalkTerm = MBTalkRouter.loanAmountTerm(e, a, amount: e.wholeLoanAmount(a.maximum * 0.6))
        XCTAssertEqual(wanted.selected?.label, "What you need")
    }

    func testTheNameButtonSaysWhatItDoes() {
        let option: MBChatOption = MBTalkRouter.loanNameOption("Alex")
        XCTAssertTrue(option.title.contains("loan"))
        XCTAssertFalse(option.consequence.isEmpty)
    }
}
