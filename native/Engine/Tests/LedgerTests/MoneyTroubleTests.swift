import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class MoneyTroubleTests: XCTestCase {
    private func player() throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 5)
        e.update { s, _, _ in
            s.week = 60
            s.loans.removeAll()
            Ledger.set(&s, to: 0)
        }
        return e
    }

    private func loan(_ e: inout GameEngine, amount: Double = 100_000, months: Int = 60) throws -> Int {
        e.update { s, _, _ in Ledger.set(&s, to: 1_000_000) }
        var id = 0
        e.update { s, _, ctx in
            if case .ok(let l) = Banking.take(kind: "cons", amount: amount, termMonths: months, state: &s, netWorth: 2_000_000, context: ctx) { id = l.id }
        }
        XCTAssertGreaterThan(id, 0)
        return id
    }

    private func sink(_ e: inout GameEngine) {
        e.update { s, _, _ in Ledger.set(&s, to: -s.overdraftLimit - 5_000) }
    }

    func testSmallerPaymentsAreLongerAndCostMore() throws {
        var e = try player()
        let id = try loan(&e)
        guard case .success(let offer) = e.loanEaseOffer(loanID: id) else { return XCTFail("no offer") }
        XCTAssertLessThan(offer.monthlyAfter, offer.monthlyNow)
        XCTAssertGreaterThan(offer.monthsAfter, offer.monthsNow)
        XCTAssertGreaterThan(offer.interestAfter, offer.interestNow)
        let owed = e.state.loans.first { $0.id == id }!.balance
        let cash = e.state.cash
        guard case .success = e.easeLoanPayments(loanID: id) else { return XCTFail("refused") }
        XCTAssertEqual(e.state.loans.first { $0.id == id }!.balance, owed, accuracy: 0.001)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.001)
        XCTAssertEqual(e.loanRecords().first { $0.id == id }!.monthsLeft, offer.monthsAfter)
        XCTAssertEqual(e.loanRecords().first { $0.id == id }!.instalment, offer.monthlyAfter, accuracy: 1)
    }

    func testSmallerPaymentsOnlyOncePerLoan() throws {
        var e = try player()
        let id = try loan(&e)
        guard case .success = e.easeLoanPayments(loanID: id) else { return XCTFail("refused") }
        let after = e.state.loans.first { $0.id == id }!.monthlyPayment
        XCTAssertEqual(e.easeLoanPayments(loanID: id), .failure(.alreadyEased))
        _ = e.repayLoan(id: id, amount: 10_000)
        XCTAssertEqual(e.easeLoanPayments(loanID: id), .failure(.alreadyEased))
        XCTAssertLessThan(e.state.loans.first { $0.id == id }!.monthlyPayment, after)
        let saved = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertNotNil(saved.loans.first { $0.id == id }!.easedWeek)
    }

    func testNoSmallerPaymentsWhileInterestOnlyOrNearTheEndOrGone() throws {
        var e = try player()
        let id = try loan(&e)
        e.update { s, _, _ in s.loans[s.loans.firstIndex { $0.id == id }!].graceUntilWeek = s.week + 4 }
        XCTAssertEqual(e.easeLoanPayments(loanID: id), .failure(.paymentExtended))
        e.update { s, _, _ in
            let i = s.loans.firstIndex { $0.id == id }!
            s.loans[i].graceUntilWeek = 0
            s.loans[i].startWeek = s.week - 250
        }
        XCTAssertEqual(e.easeLoanPayments(loanID: id), .failure(.tooShort))
        XCTAssertEqual(e.easeLoanPayments(loanID: 999_999), .failure(.noLoan))
    }

    func testThePageIsRaisedWithTheGraceAndSeenOnce() throws {
        var e = try player()
        XCTAssertFalse(e.moneyTroubleUnseen)
        XCTAssertNil(e.moneyTrouble())
        sink(&e)
        e.runFailureChecks()
        XCTAssertTrue(e.moneyTroubleUnseen)
        let t = try XCTUnwrap(e.moneyTrouble())
        XCTAssertEqual(t.weeksLeft, Banking.graceWeeks)
        XCTAssertEqual(t.shortage, -e.state.cash, accuracy: 0.001)
        e.markMoneyTroubleSeen()
        XCTAssertFalse(e.moneyTroubleUnseen)
        e.update { s, _, _ in s.week += 1 }
        e.runFailureChecks()
        XCTAssertFalse(e.moneyTroubleUnseen)
        e.update { s, _, _ in Ledger.set(&s, to: 1_000_000) }
        e.runFailureChecks()
        XCTAssertNil(e.moneyTrouble())
    }

    func testNoGameOverBeforeAWeekOfWarning() throws {
        var e = try player()
        e.update { s, _, _ in Ledger.set(&s, to: 10) }
        e.runFailureChecks()
        XCTAssertFalse(e.state.isGameOver)
        XCTAssertTrue(e.moneyTroubleUnseen)
        XCTAssertNotNil(e.moneyTrouble())
        e.runFailureChecks()
        XCTAssertFalse(e.state.isGameOver)
        e.update { s, _, _ in s.week += 1 }
        e.runFailureChecks()
        XCTAssertTrue(e.state.isGameOver)
    }

    func testWaysOutComeFromWhatIsIdle() throws {
        var e = try player()
        e.update { s, _, _ in
            s.addHolding(.equipment, owner: s.playerOwner, detail: ["mbv": .number(4_000)])
            s.addHolding(.stockLot, owner: s.playerOwner, detail: [MarketStockDetail.quantity: .number(100), MarketStockDetail.unitCost: .number(9)])
        }
        sink(&e)
        e.runFailureChecks()
        let t = try XCTUnwrap(e.moneyTrouble())
        XCTAssertTrue(t.ways.contains { $0.kind == .sellMachine && $0.amount == 4_000 && $0.target == .marketplace })
        XCTAssertTrue(t.ways.contains { $0.kind == .sellStock && $0.amount == 900 })
        XCTAssertEqual(t.sellFirst.first?.value, 900)
        XCTAssertEqual(t.sellFirst.first?.raises, 675)
    }
}
