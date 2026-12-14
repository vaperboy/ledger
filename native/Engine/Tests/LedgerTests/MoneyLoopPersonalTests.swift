import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation
import Investments

final class MoneyLoopPersonalTests: XCTestCase {
    func testFundIndexBuyThenSellSameWeek() throws {
        var e = try MoneyLoop.rich()
        let a = MoneyLoop.book(e)
        XCTAssertEqual(e.buyInvestment(.fund, symbol: "idx", amount: 10_000_000), .ok)
        let mid = MoneyLoop.book(e)
        MoneyLoop.noGain("index fund after buying", from: a, to: mid)
        e.sellInvestment(.fund, symbol: "idx", fraction: 1)
        MoneyLoop.noGain("index fund round trip", from: a, to: MoneyLoop.book(e))
    }

    func testCryptoBuyThenSellSameWeek() throws {
        var e = try MoneyLoop.rich()
        let symbols = (e.state.rest[StateKey.crypto]?.object.keys.sorted() ?? [])
        XCTAssertFalse(symbols.isEmpty)
        for sym in symbols {
            var c = e
            let a = MoneyLoop.book(c)
            guard c.buyInvestment(.crypto, symbol: sym, amount: 10_000_000) == .ok else { continue }
            MoneyLoop.noGain("crypto \(sym) after buying", from: a, to: MoneyLoop.book(c))
            c.sellInvestment(.crypto, symbol: sym, fraction: 1)
            MoneyLoop.noGain("crypto \(sym) round trip", from: a, to: MoneyLoop.book(c))
        }
        _ = e.state.week
    }

    func testBuyInvestmentWithNegativeAmountPaysNothing() throws {
        var e = try MoneyLoop.rich()
        let a = MoneyLoop.book(e)
        _ = e.buyInvestment(.fund, symbol: "idx", amount: -5_000_000)
        _ = e.buyInvestment(.crypto, symbol: "btc", amount: -5_000_000)
        MoneyLoop.noGain("negative investment amount", from: a, to: MoneyLoop.book(e))
    }

    func testInvestmentSellFractionAboveOneIsClamped() throws {
        var e = try MoneyLoop.rich()
        XCTAssertEqual(e.buyInvestment(.fund, symbol: "idx", amount: 1_000_000), .ok)
        let a = MoneyLoop.book(e)
        e.sellInvestment(.fund, symbol: "idx", fraction: 50)
        let b = MoneyLoop.book(e)
        XCTAssertLessThanOrEqual(b.cash, a.cash + 1_000_000, "selling with fraction 50 paid \(MoneyLoop.money(b.cash - a.cash)) for a position bought at 1000000")
        e.sellInvestment(.fund, symbol: "idx", fraction: 1)
        XCTAssertEqual(MoneyLoop.book(e).cash, b.cash, accuracy: 0.01, "second sale of an empty position still paid")
    }

    func testFixedDepositWithNegativeAmount() throws {
        var e = try MoneyLoop.rich()
        let a = MoneyLoop.book(e)
        _ = e.openDeposit(amount: -5_000_000, weeks: 1)
        MoneyLoop.noGain("fixed deposit opened with amount -5000000", from: a, to: MoneyLoop.book(e))
    }

    func testFixedDepositOpenThenBreakSameWeek() throws {
        var e = try MoneyLoop.rich()
        let a = MoneyLoop.book(e)
        XCTAssertTrue(e.openDeposit(amount: 5_000_000, weeks: 52))
        e.update { s, _, c in Brokerage.liquidate(&s, need: s.cash + 1, currency: c.homeCurrency(s)) }
        MoneyLoop.noGain("fixed deposit opened and broken", from: a, to: MoneyLoop.book(e))
    }

    func testFixedDepositMaturedInterestNotPaidTwice() throws {
        var e = try MoneyLoop.rich()
        XCTAssertTrue(e.openDeposit(amount: 5_000_000, weeks: 2))
        let start = e.state.cash
        for _ in 0..<(7 * 12) { e.nextDay() }
        let rate = 0.2
        XCTAssertLessThanOrEqual(e.state.cash - start, 5_000_000 * (1 + rate), "deposit returned more than principal plus a plausible interest")
        XCTAssertTrue((e.state.rest[StateKey.investments]?["deposits"].array ?? []).isEmpty)
    }

    func testManagedFundDepositThenWithdrawSameWeek() throws {
        var e = try MoneyLoop.rich()
        let c = e.fundManagerCandidates()
        let id = try XCTUnwrap(c.first?.id)
        let a = MoneyLoop.book(e)
        XCTAssertEqual(e.hireFundManager(personID: id, mandate: .aggressive, amount: 10_000_000), .ok)
        MoneyLoop.noGain("managed fund after hiring", from: a, to: MoneyLoop.book(e))
        XCTAssertTrue(e.withdrawFromFundManager(1e12))
        MoneyLoop.noGain("managed fund round trip", from: a, to: MoneyLoop.book(e))
    }

    func testManagedFundAddNegativeAndWithdrawNegative() throws {
        var e = try MoneyLoop.rich()
        let id = try XCTUnwrap(e.fundManagerCandidates().first?.id)
        XCTAssertEqual(e.hireFundManager(personID: id, mandate: .balanced, amount: 10_000_000), .ok)
        let a = MoneyLoop.book(e)
        _ = e.addToFundManager(-3_000_000)
        _ = e.withdrawFromFundManager(-3_000_000)
        MoneyLoop.noGain("managed fund with negative amounts", from: a, to: MoneyLoop.book(e))
    }

    func testManagedFundDismissAfterHireReturnsNoMoreThanPaid() throws {
        var e = try MoneyLoop.rich()
        let id = try XCTUnwrap(e.fundManagerCandidates().first?.id)
        let a = MoneyLoop.book(e)
        XCTAssertEqual(e.hireFundManager(personID: id, mandate: .aggressive, amount: 10_000_000), .ok)
        XCTAssertTrue(e.dismissFundManager())
        MoneyLoop.noGain("managed fund hire then dismiss", from: a, to: MoneyLoop.book(e))
    }

    func testConsumerLoanBorrowThenRepaySameWeek() throws {
        var e = try MoneyLoop.rich()
        let off = e.loanOffer(kind: "cons", amount: 0)
        XCTAssertGreaterThan(off.maximum, 5000, "no consumer loan offered, probe cannot run")
        let a = MoneyLoop.book(e)
        XCTAssertEqual(e.takeLoan(kind: "cons", amount: off.maximum, termMonths: 12), .ok)
        let loan = try XCTUnwrap(e.state.loans.last)
        XCTAssertTrue(e.repayLoan(id: loan.id, amount: loan.balance))
        MoneyLoop.noGain("consumer loan borrow and repay", from: a, to: MoneyLoop.book(e))
    }

    func testLoanTermExtremesNeverMakeTheBankPayYou() throws {
        for term in [-12, -1, 0, 1, 1_000_000] {
            var e = try MoneyLoop.rich()
            let off = e.loanOffer(kind: "cons", amount: 0)
            guard e.takeLoan(kind: "cons", amount: off.maximum, termMonths: term) == .ok, let loan = e.state.loans.last else { continue }
            XCTAssertTrue(loan.monthlyPayment.isFinite && loan.monthlyPayment > 0, "term \(term) months gives a monthly payment of \(loan.monthlyPayment) on \(MoneyLoop.money(loan.originalAmount))")
            let afterDraw = e.state.cash
            for _ in 0..<(7 * 9) { e.nextDay() }
            XCTAssertLessThanOrEqual(e.state.cash, afterDraw + 1_000_000, "term \(term): cash rose from \(MoneyLoop.money(afterDraw)) to \(MoneyLoop.money(e.state.cash)) over nine weeks with a loan open")
        }
    }

    func testNegativeRepayDoesNotPay() throws {
        var e = try MoneyLoop.rich()
        let off = e.loanOffer(kind: "cons", amount: 0)
        XCTAssertEqual(e.takeLoan(kind: "cons", amount: off.maximum, termMonths: 12), .ok)
        let loan = try XCTUnwrap(e.state.loans.last)
        let a = MoneyLoop.book(e)
        _ = e.repayLoan(id: loan.id, amount: -1_000_000)
        let b = MoneyLoop.book(e)
        XCTAssertLessThanOrEqual(b.cash, a.cash + MoneyLoop.tolerance, "repaying -1000000 moved cash from \(MoneyLoop.money(a.cash)) to \(MoneyLoop.money(b.cash))")
        XCTAssertGreaterThanOrEqual(e.state.loans.first { $0.id == loan.id }?.balance ?? 0, loan.balance - 1, "repaying a negative amount raised or changed the loan balance")
    }

    func testSecuredAndCollectionLoansBorrowThenRepaySameWeek() throws {
        for kind in ["secured", "lomb"] {
            var e = try MoneyLoop.rich()
            let off = e.loanOffer(kind: kind, amount: 0)
            guard off.maximum >= 5000 else { continue }
            let a = MoneyLoop.book(e)
            guard e.takeLoan(kind: kind, amount: off.maximum, termMonths: 12) == .ok, let loan = e.state.loans.last else { continue }
            XCTAssertTrue(e.repayLoan(id: loan.id, amount: loan.balance))
            MoneyLoop.noGain("\(kind) loan borrow and repay", from: a, to: MoneyLoop.book(e))
        }
    }

    func testOverdraftCostsMoreThanItPays() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 92)
        e.update { s, _, _ in Ledger.move(&s, -(s.cash + 200_000), why: "Drain") }
        let a = e.state.cash
        XCTAssertLessThan(a, 0)
        for _ in 0..<(7 * 4) { e.nextDay() }
        XCTAssertLessThanOrEqual(e.state.cash, a + 50_000, "an overdrawn account of \(MoneyLoop.money(a)) grew to \(MoneyLoop.money(e.state.cash)) in four weeks with no other cause")
    }

    func testBankruptcyRestartKeepsNoMoney() throws {
        var old = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 92, story: .fresh, tradeID: "cafe", companyName: "Test Cafe", tutorial: false)
        old.update { s, _, _ in
            Ledger.move(&s, 900_000_000, why: "Test funds")
            s.rest["fundPx"] = .object(["idx": 100, "bond": 100, "mm": 100])
        }
        _ = old.buyInvestment(.fund, symbol: "idx", amount: 50_000_000)
        _ = old.openDeposit(amount: 50_000_000, weeks: 10)
        let fresh = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 92, story: .fresh, tradeID: "cafe", companyName: "Test Cafe", tutorial: false)
        let restarted = try BankruptcyRestart.restart(from: old, tutorial: false)
        XCTAssertLessThanOrEqual(restarted.state.cash, fresh.state.cash * 1.5, "restart gave cash \(MoneyLoop.money(restarted.state.cash)) against \(MoneyLoop.money(fresh.state.cash)) for a fresh game")
        XCTAssertLessThanOrEqual(restarted.netWorth.total, fresh.netWorth.total * 1.5, "restart net worth \(MoneyLoop.money(restarted.netWorth.total)) against fresh \(MoneyLoop.money(fresh.netWorth.total))")
    }

    func testFixedDepositWithZeroOrNotANumberAmountIsRefused() throws {
        for amount in [0.0, Double.nan, Double.infinity] {
            var e = try MoneyLoop.rich()
            let a = MoneyLoop.book(e)
            XCTAssertFalse(e.openDeposit(amount: amount, weeks: 13), "deposit of \(amount) opened")
            XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
        }
    }

    func testRepayWithZeroOrNotANumberAmountDoesNothing() throws {
        for amount in [0.0, Double.nan, -Double.infinity] {
            var e = try MoneyLoop.rich()
            let off = e.loanOffer(kind: "cons", amount: 0)
            XCTAssertEqual(e.takeLoan(kind: "cons", amount: off.maximum, termMonths: 12), .ok)
            let loan = try XCTUnwrap(e.state.loans.last)
            let a = MoneyLoop.book(e)
            XCTAssertFalse(e.repayLoan(id: loan.id, amount: amount))
            XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
            XCTAssertEqual(e.state.loans.first { $0.id == loan.id }?.balance ?? 0, loan.balance, accuracy: 0.01)
        }
    }

    func testLoanWithANotANumberAmountIsDeclined() throws {
        var e = try MoneyLoop.rich()
        let a = MoneyLoop.book(e)
        let loans = e.state.loans.count
        XCTAssertEqual(e.takeLoan(kind: "cons", amount: .nan, termMonths: 12), .declined)
        XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
        XCTAssertEqual(e.state.loans.count, loans)
    }

    func testLoanTermOutsideTheOfferedRangeIsDeclined() throws {
        for term in [-12, 0, 11, 121, 1_000_000] {
            var e = try MoneyLoop.rich()
            let off = e.loanOffer(kind: "cons", amount: 0)
            let loans = e.state.loans.count
            XCTAssertEqual(e.takeLoan(kind: "cons", amount: off.maximum, termMonths: term), .declined, "term \(term)")
            XCTAssertEqual(e.state.loans.count, loans)
        }
        for term in GameEngine.loanTermChoices + [13, 47, 119] {
            var e = try MoneyLoop.rich()
            let off = e.loanOffer(kind: "cons", amount: 0)
            XCTAssertEqual(e.takeLoan(kind: "cons", amount: off.maximum, termMonths: term), .ok, "term \(term)")
        }
    }

    func testNotANumberInvestmentAmountOrFractionMovesNothing() throws {
        var e = try MoneyLoop.rich()
        XCTAssertEqual(e.buyInvestment(.fund, symbol: "idx", amount: 10_000_000), .ok)
        let a = MoneyLoop.book(e)
        XCTAssertEqual(e.buyInvestment(.fund, symbol: "idx", amount: .nan), .tooSmall)
        XCTAssertEqual(e.buyInvestment(.crypto, symbol: "btc", amount: .infinity), .tooSmall)
        e.sellInvestment(.fund, symbol: "idx", fraction: .nan)
        let b = MoneyLoop.book(e)
        XCTAssertEqual(b.cash, a.cash, accuracy: 0.01)
        XCTAssertEqual(b.worth, a.worth, accuracy: 1)
    }
}
