import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class UnsecuredLoanLimitTests: XCTestCase {
    private func newPlayer(credit: Double = 90) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 5)
        e.update { s, _, _ in s.loans.removeAll(); s.credit = credit }
        return e
    }

    private func floorToThousand(_ x: Double) -> Double { (x / 1000).rounded(.down) * 1000 }

    func testANewPlayerMayBorrowFiveTimesTheStartingIncome() throws {
        let e = try newPlayer()
        let income = Banking.startingIncomeMonths * e.context.homeCountry(e.state).medianMonthlyWage
        XCTAssertEqual(Banking.yearlyIncome(e.state, context: e.context), income, accuracy: 0.01)
        XCTAssertEqual(e.loanOffer(kind: "cons", amount: 1).maximum, floorToThousand(income * 5), accuracy: 0.5)
    }

    func testIncomeComesFromTheLastTwelveMonthsOfTheBooks() throws {
        var e = try newPlayer()
        e.update { s, _, _ in
            for m in 0..<14 { s.books.closeMonth(monthIndex: m, cash: 0) }
            s.books.history = (0..<14).map { MonthRecord(monthIndex: $0, revenue: 0, profit: $0 < 2 ? 9_000_000 : 100_000, cash: 0) }
        }
        let expected = 12 * 100_000.0
        XCTAssertEqual(Banking.yearlyIncome(e.state, context: e.context), max(expected, Banking.startingIncomeMonths * e.context.homeCountry(e.state).medianMonthlyWage), accuracy: 0.01)
        e.update { s, _, _ in s.books.history = (0..<12).map { MonthRecord(monthIndex: $0, revenue: 0, profit: 5_000_000, cash: 0) } }
        XCTAssertEqual(Banking.yearlyIncome(e.state, context: e.context), 60_000_000, accuracy: 0.01)
        XCTAssertEqual(e.loanOffer(kind: "cons", amount: 1).maximum, floorToThousand(300_000_000), accuracy: 0.5, "five times the yearly income")
    }

    func testWhatIsAlreadyOwedWithoutSecurityComesOffTheLimit() throws {
        var e = try newPlayer()
        let before = e.loanOffer(kind: "cons", amount: 1).maximum
        let amount = floorToThousand(before / 4)
        XCTAssertEqual(e.takeLoan(kind: "cons", amount: amount, termMonths: 36), .ok)
        XCTAssertEqual(e.loanOffer(kind: "cons", amount: 1).maximum, floorToThousand(before - amount), accuracy: 0.5)
    }

    func testTheCreditBandScalesAndClosesTheLimit() throws {
        let best = try newPlayer(credit: 90).loanOffer(kind: "cons", amount: 1)
        let weak = try newPlayer(credit: 40).loanOffer(kind: "cons", amount: 1)
        let poor = try newPlayer(credit: 10).loanOffer(kind: "cons", amount: 1)
        XCTAssertEqual(weak.maximum, floorToThousand(best.maximum / 2), accuracy: 1000)
        XCTAssertEqual(poor.maximum, 0)
        XCTAssertGreaterThan(weak.margin, best.margin, "a weaker score pays a higher margin")
    }

    func testTheRateIsTheCentralBankRatePlusTheMarginForTheCreditScore() throws {
        for credit in [90.0, 70, 55, 40] {
            var e = try newPlayer(credit: credit)
            e.update { s, _, _ in s.credit = credit }
            let amount = floorToThousand(e.loanOffer(kind: "cons", amount: 1).maximum / 4)
            XCTAssertEqual(e.takeLoan(kind: "cons", amount: amount, termMonths: 36), .ok)
            let loan = try XCTUnwrap(e.state.loans.last)
            XCTAssertEqual(loan.margin, Banking.creditMargin(credit) + 0.03, accuracy: 1e-9)
            let inst = Banking.instalment(of: loan, state: e.state, context: e.context)
            XCTAssertEqual(inst.yearlyRate, e.state.economy.policyRate + loan.margin, accuracy: 1e-9)
        }
    }

    func testTheStartLoanForNewPlayersStaysOnTheBook() throws {
        var found = 0
        for code in ["UK", "NO", "US"] {
            let e = try GameEngine.newTestGame(countryCode: code, playerName: "Tester", seed: 7)
            found += e.state.loans.filter { $0.kind == "start" }.count
        }
        XCTAssertGreaterThan(found, 0)
    }

    func testALoanCarriesNoCompanyAndNoGuarantee() throws {
        var e = try newPlayer()
        let amount = floorToThousand(e.loanOffer(kind: "cons", amount: 1).maximum / 4)
        XCTAssertEqual(e.takeLoan(kind: "cons", amount: amount, termMonths: 36), .ok)
        let loan = try XCTUnwrap(e.state.loans.last)
        XCTAssertNil(loan.raw["co"])
        XCTAssertNil(loan.raw["guar"])
        XCTAssertEqual(loan.kind, "cons")
        XCTAssertNil(loan.security)
        XCTAssertEqual(e.loanRecords().first { $0.id == loan.id }?.borrowerName, "Tester")
    }

    func testNewLoansAreBlockedDuringTheFourWeekGracePeriod() throws {
        var e = try newPlayer()
        XCTAssertGreaterThan(e.loanOffer(kind: "cons", amount: 1).maximum, 0)
        e.update { s, _, _ in Banking.startGrace(&s) }
        XCTAssertEqual(Banking.graceWeeks, 4)
        XCTAssertEqual(e.loanOffer(kind: "cons", amount: 1).maximum, 0)
        XCTAssertTrue(e.loanAssessment(kind: "cons").refusal?.contains("grace period") ?? false)
        XCTAssertTrue(LoanChecks.lendingBlocked(e.state))
        let docs = LoanDocuments(fullName: "Tester", incomeProof: .payslips)
        guard case .refused = e.applyForLoan(kind: "cons", amount: 10_000, termMonths: 36, documents: docs, agreed: true) else { return XCTFail("refused during grace") }
        e.update { s, _, _ in s.week += Banking.graceWeeks }
        XCTAssertNil(Banking.graceUntil(e.state))
        XCTAssertGreaterThan(e.loanOffer(kind: "cons", amount: 1).maximum, 0)
    }

    func testNoBusinessLoanKindIsOffered() throws {
        let e = try newPlayer()
        XCTAssertEqual(e.loanOffer(kind: "biz", amount: 1).maximum, 0)
        XCTAssertFalse(e.loanAssessment(kind: "biz").approved)
    }
}
