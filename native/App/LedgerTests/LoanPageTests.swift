import XCTest
@testable import Ledger

@MainActor
final class LoanPageTests: XCTestCase {
    func testALoanIsCalledWhatItPaidFor() {
        XCTAssertEqual(LoanWords.title(name: "Machine finance: Coffee machine", bought: "Coffee machine"), "Coffee machine loan")
        XCTAssertEqual(LoanWords.title(name: "Tax loan (secured on your companies)", bought: nil), "Tax loan")
        XCTAssertEqual(LoanWords.title(name: "Start-up loan", bought: nil), "Start-up loan")
    }

    func testTheSentenceSaysWhyTheBankLentTheMoney() {
        XCTAssertEqual(LoanWords.sentence(kind: "secured", name: "Machine finance: Coffee machine", bought: "Coffee machine", usedAt: "Nilsen Kaffe", secured: .equipment),
                       "The bank lent you this to buy the coffee machine at Nilsen Kaffe.")
        XCTAssertEqual(LoanWords.sentence(kind: "start", name: "Start-up loan", bought: nil, usedAt: nil, secured: nil),
                       "The bank lent you this to start your first business.")
        XCTAssertEqual(LoanWords.sentence(kind: "secured", name: "Secured loan", bought: nil, usedAt: nil, secured: .building),
                       "If you cannot pay, the bank can sell your building.")
        XCTAssertNil(LoanWords.sentence(kind: "cons", name: "Consumer loan", bought: nil, usedAt: nil, secured: nil))
    }

    func testPaymentsAreNumberedInTheWholeLoan() {
        XCTAssertEqual(LoanWords.number(1, term: 36, monthsLeft: 22), "15 of 36")
    }
}

@MainActor
final class GroupNameWordsTests: XCTestCase {
    func testTheNamePageSaysWhatWillHappen() {
        XCTAssertEqual(GroupNameWords.title(typed: "Nilsen", problem: nil), "What is your group called?")
        XCTAssertEqual(GroupNameWords.title(typed: "", problem: nil), "Empty works too.")
        XCTAssertEqual(GroupNameWords.title(typed: "x.com", problem: "A name cannot be a web address."), "That name does not work.")
    }
}
