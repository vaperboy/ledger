import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class OneLoanRateRuleTests: XCTestCase {
    private func gameWithContactDiscount() throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 11)
        e.update { s, _, _ in
            var contacts = s.rest[StateKey.contacts] ?? .object([:])
            contacts["loanCut"] = .object(["until": .number(Double(s.week + 40)), "cut": 0.005])
            s.rest[StateKey.contacts] = contacts
        }
        return e
    }

    private func loan(margin: Double, balance: Double, kind: String = "cons") -> Loan {
        var l = Loan(raw: [:])
        l.kind = kind; l.margin = margin; l.balance = balance; l.originalAmount = balance
        return l
    }

    func testTheBankQuoteUsesTheContactDiscount() throws {
        let e = try gameWithContactDiscount()
        let quote = e.loanQuote(kind: "cons", amount: 20_000, termMonths: 60)
        let off = e.loanOffer(kind: "cons", amount: 20_000)
        XCTAssertEqual(quote.yearlyRate, Banking.rate(margin: off.margin, state: e.state), accuracy: 1e-12)
        XCTAssertEqual(quote.yearlyRate, e.state.economy.policyRate + off.margin - 0.005, accuracy: 1e-12)
    }

    func testAPropertyLoanOutsideTheBankAppAccruesInterestAtTheDiscountedRate() throws {
        var e = try gameWithContactDiscount()
        var id = 0
        e.update { s, _, _ in
            var l = self.loan(margin: 0.03, balance: 100_000)
            l.id = s.makeID(); id = l.id
            s.loans.append(l)
        }
        let l = try XCTUnwrap(e.state.loans.first { $0.id == id })
        XCTAssertEqual(RentalUnits.loanInterestWeekly(e.state, loanID: id), l.balance * Banking.rate(of: l, state: e.state) / 52, accuracy: 1e-9)
    }

    func testTheStartLoanPaymentIsWorkedOutByTheBankRule() throws {
        var e = try gameWithContactDiscount()
        e.update { s, _, _ in
            s.loans.removeAll { $0.kind == "start" }
            var l = self.loan(margin: Banking.startLoanMargin, balance: 50_000, kind: "start")
            l.id = s.makeID(); l.termMonths = 60
            s.loans.append(l)
            let country = try! CountryBook.bundled()["UK"]!
            StartLoanSizing.raise(&s, to: 80_000, country: country)
            let raised = s.loans.first { $0.kind == "start" }!
            XCTAssertEqual(raised.monthlyPayment, Banking.payment(principal: 80_000, margin: Banking.startLoanMargin, months: Double(country.startLoanTermMonths), state: s), accuracy: 1e-9)
        }
    }

    func testTheMinimumRateAndDiscountApplyToEveryNewLoan() throws {
        var e = try gameWithContactDiscount()
        e.update { s, _, _ in
            s.economy.policyRate = 0.001
            XCTAssertEqual(Banking.rate(margin: 0.0, state: s), 0.005, accuracy: 1e-12)
            XCTAssertEqual(Banking.rate(margin: 0.05, state: s), 0.001 + 0.05 - 0.005, accuracy: 1e-12)
        }
    }
}
