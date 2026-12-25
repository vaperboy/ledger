import XCTest
import GameCore
import Finance
import Simulation

final class LoanLengthTests: XCTestCase {
    private func check(_ e: GameEngine, _ id: Int, _ week: Int, file: StaticString = #filePath, line: UInt = #line) throws {
        guard let record = e.loanRecords().first(where: { $0.id == id }) else { return }
        XCTAssertEqual(record.monthsLeft, e.loanPayoff(loanID: id)?.monthsLeft, "week \(week): the loan page and the payment plan disagree", file: file, line: line)
        XCTAssertEqual(record.monthsLeft, e.loanMonthsLeft(loanID: id), "week \(week)", file: file, line: line)
        XCTAssertEqual(record.monthsLeft, e.bankAccount(.personal)?.loans.first { $0.id == id }?.monthsLeft, "week \(week)", file: file, line: line)
        XCTAssertLessThanOrEqual(abs(record.monthsLeft - e.loanSchedule(loanID: id).count), 1, "week \(week)", file: file, line: line)
    }

    private func play(_ e: inout GameEngine, loan id: Int, weeks: Int) throws {
        for week in 0..<weeks {
            e.update { s, _, context in
                s.cash = max(s.cash, 10_000_000)
                Banking.collectMonthlyInstalments(state: &s, context: context)
                s.week += 1
            }
            try check(e, id, week)
        }
    }

    func testTheStartLoanHasOneLengthEverywhere() throws {
        var e = try ScenarioTests.engine("GB")
        let id = try XCTUnwrap(e.state.loans.first { $0.kind == "start" }?.id)
        try play(&e, loan: id, weeks: 30)
    }

    func testAConsumerLoanHasOneLengthEverywhere() throws {
        var e = try ScenarioTests.engine("NO")
        e.update { s, _, _ in
            var l = Loan(raw: [:])
            l.id = s.makeID(); l.kind = "cons"; l.name = "Consumer loan"; l.balance = 100_000; l.originalAmount = 100_000; l.margin = 0.05; l.termMonths = 36; l.startWeek = s.week
            l.monthlyPayment = Banking.payment(principal: 100_000, margin: 0.05, months: 36, state: s)
            s.loans.append(l)
        }
        let id = try XCTUnwrap(e.state.loans.last?.id)
        try play(&e, loan: id, weeks: 30)
    }
}
