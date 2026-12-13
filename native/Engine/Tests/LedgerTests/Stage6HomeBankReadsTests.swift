import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class Stage6HomeBankReadsTests: XCTestCase {
    private func player() throws -> GameEngine {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 5)
        e.update { s, _, _ in
            s.week = 60
            s.loans.removeAll()
            Ledger.set(&s, to: 0)
        }
        return e
    }

    func testMonthProfitReadsThePlayerBooks() throws {
        var e = try player()
        e.update { s, _, _ in
            s.books.add("rev", 9_000)
            s.books.add("wages", 4_000)
        }
        XCTAssertEqual(e.playerMonthProfit, e.state.books.profit(.month), accuracy: 1e-9)
        XCTAssertEqual(e.playerMonthProfit, 5_000, accuracy: 1e-9)
    }

    func testBusinessResultsShowSalesAndEstimatedProfitAndNothingElse() throws {
        var e = try player()
        e.update { s, _, _ in Ledger.move(&s, 600_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { return XCTFail("start") }
        let before = try XCTUnwrap(e.businessResults(companyID: id))
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            var a = s.companies[i].activity
            a.add("rev", 1_000)
            a.add("wages", 300)
            s.companies[i].activity = a
        }
        let r = try XCTUnwrap(e.businessResults(companyID: id))
        XCTAssertEqual(r.week.sales - before.week.sales, 1_000, accuracy: 1e-9)
        XCTAssertEqual(r.week.estimatedProfit - before.week.estimatedProfit, 700, accuracy: 1e-9)
        XCTAssertEqual(r.year.sales - before.year.sales, 1_000, accuracy: 1e-9)
        XCTAssertNil(e.businessResults(companyID: 99_999))
    }

    func testLoanOffersShowBothLimitsAndPauseDuringGrace() throws {
        var e = try player()
        e.update { s, _, _ in
            s.addHolding(.equipment, owner: s.playerOwner, detail: ["rec": .object(["bv": .number(100_000)])])
        }
        let open = e.loanOffers
        XCTAssertNil(open.pausedReason)
        XCTAssertGreaterThan(open.unsecuredLimit, 0)
        XCTAssertEqual(open.securedLimit, 70_000, accuracy: 1)
        e.update { s, _, _ in Banking.startGrace(&s) }
        let paused = e.loanOffers
        XCTAssertNotNil(paused.pausedReason)
        XCTAssertEqual(paused.unsecuredLimit, 0)
        XCTAssertEqual(paused.securedLimit, 0)
    }

    func testTaxPageCarriesLossesAndDueAmount() throws {
        var e = try player()
        e.update { s, _, _ in
            s.rest[StateKey.taxLossLots] = LossCarry(lots: [.init(year: GameCalendar.year(week: s.week) - 1, amount: 2_000)]).json
            s.books.add("rev", 50_000)
        }
        let page = e.playerTaxPage
        XCTAssertEqual(page.lossCarriedOver, 2_000, accuracy: 1e-9)
        XCTAssertEqual(page.profitThisYear, 50_000, accuracy: 1e-9)
        XCTAssertGreaterThan(page.profitTaxRate, 0)
        XCTAssertGreaterThanOrEqual(page.dueAtYearEnd, 0)
        XCTAssertFalse(page.yearEndText.isEmpty)
    }
}

final class BankTransactionDetailTests: XCTestCase {
    func testEveryStatementLineCarriesAReasonAPlayerCanRead() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11)
        e.update { s, _, _ in Ledger.move(&s, 600_000_000, why: "Test funds") }
        guard case .success = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { return XCTFail("start") }
        for _ in 0..<12 { _ = e.nextDay() }
        XCTAssertFalse(e.state.statement.isEmpty)
        for i in e.state.statement.indices {
            let d = try XCTUnwrap(e.bankTransactionDetail(id: "me-\(i)"))
            XCTAssertGreaterThan(d.why.count, 12, d.transaction.label)
            XCTAssertFalse(d.who.isEmpty, d.transaction.label)
            XCTAssertFalse(d.why.contains("nil") || d.why.contains("__"), d.why)
        }
        XCTAssertNil(e.bankTransactionDetail(id: "me-99999"))
        XCTAssertNil(e.bankTransactionDetail(id: "x"))
    }
}
