import XCTest
import GameCore
import Countries
import Finance
@testable import Simulation

final class TaxSettlementTests: XCTestCase {
    private func game() throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        e.update { s, _, _ in
            Ledger.set(&s, to: 0)
            s.loans.removeAll()
            s.tax = PersonalTaxYear(raw: ["ytd": 0, "paid": 0, "wage": 0, "div": 0, "ytdDiv": 0, "withheld": 0, "gain": 0, "int": 0, "shield": 0])
        }
        return e
    }

    private func finalNotice(_ e: inout GameEngine) throws -> Int {
        e.update { s, data, ctx in
            TaxBills.accrue(&s, ctx.homeCurrency(s).scaledPrice(100_000_000))
            TaxSettlement.issueBill(&s, context: ctx)
            for _ in 0..<45 {
                s.day += 1
                if s.day > 6 { s.day = 0; s.week += 1 }
                TaxSettlement.day(&s, data: data, context: ctx)
            }
        }
        return try XCTUnwrap(e.state.messages.first { $0.status == "open" && $0.actionID == PersonalFinance.dueAction }).id
    }

    func testAPaymentPlanClearsTheBill() throws {
        var e = try game()
        let id = try finalNotice(&e)
        let owed = TaxBills.billDue(e.state)
        XCTAssertTrue(e.answer(messageID: id, option: 2), "a payment plan is allowed")
        XCTAssertEqual(TaxBills.owed(e.state), 0)
        XCTAssertEqual(e.state.loans.first { $0.name == "Tax payment plan" }?.balance ?? 0, owed, accuracy: 1)
    }

    func testAnswersThatCannotWorkSayWhyBeforeTheyAreTapped() throws {
        var e = try game()
        let id = try finalNotice(&e)
        let investments = try XCTUnwrap(e.refusal(messageID: id, option: 0))
        XCTAssertTrue(investments.hasPrefix("Your investments are worth"), investments)
        XCTAssertNotNil(e.refusal(messageID: id, option: 1), "no companies to lend against")
        XCTAssertNil(e.refusal(messageID: id, option: 2), "a payment plan always works")
        XCTAssertFalse(e.answer(messageID: id, option: 0))
        XCTAssertTrue(e.answer(messageID: id, option: 2))
        XCTAssertNil(e.refusal(messageID: id, option: 0), "an answered bill refuses nothing")
    }

    func testRefusingTakesTheBalanceFromTheAccount() throws {
        var e = try game()
        let id = try finalNotice(&e)
        let cash0 = e.state.cash, owed = TaxBills.billDue(e.state)
        XCTAssertTrue(e.answer(messageID: id, option: 3))
        XCTAssertEqual(TaxBills.owed(e.state), 0)
        XCTAssertEqual(cash0 - e.state.cash, owed, accuracy: 1)
    }

    func testMonthlyEstimateIsStoredAndTheCreditLineGrowsWithWealth() throws {
        var e = try game()
        e.update { s, data, ctx in
            let cur = ctx.homeCurrency(s)
            let base = cur.scaledPrice(25000)
            s.credit = 70
            Ledger.move(&s, cur.scaledPrice(500_000_000), why: "Test funds")
            s.tax.dividends = cur.scaledPrice(1_000_000)
            TaxSettlement.refresh(&s, data: data, context: ctx)
            XCTAssertNotNil(PersonalFinance.storedEstimate(s))
            XCTAssertGreaterThan(PersonalFinance.storedEstimate(s)?.dividendTax ?? 0, 0)
            XCTAssertGreaterThan(s.overdraftLimit, base, "wealth raises the line")
        }
        XCTAssertGreaterThan(e.taxEstimate().total, 0)
    }
}
