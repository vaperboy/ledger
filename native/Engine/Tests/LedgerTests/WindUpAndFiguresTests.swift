import Countries
import XCTest
import GameCore
import Finance
import Businesses
import Simulation

final class WindUpAndFiguresTests: XCTestCase {
    private func game() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 21)
        e.update { s, _, _ in Ledger.move(&s, 40_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else {
            XCTFail("start"); throw SetupFailure("no company")
        }
        _ = e.quickSetup(companyID: id)
        return (e, id)
    }

    private func midWeek(_ e: inout GameEngine, day: Int) {
        for _ in 0..<(7 * 6) { e.nextDay() }
        while e.state.day != day { e.nextDay() }
    }

    func testWindUpMidWeekPaysOnceAndLeavesNoStrayCash() throws {
        var (e, id) = try game()
        midWeek(&e, day: 2)
        let worth = e.state.cash
        let terms = try XCTUnwrap(e.windUpTerms(companyID: id))
        XCTAssertEqual(e.windUpEstimate(companyID: id), terms.toOwner)
        let payout = terms.toOwner - terms.fromAccount
        XCTAssertEqual(e.windUpCompany(companyID: id, now: 1_000), true)
        XCTAssertEqual(e.state.cash, worth, accuracy: 1, "nothing is paid before the closing sale ends")
        e.settleClosingAuctions(now: 1_000 + 3 * 86_400)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.status, .sold)
        XCTAssertEqual(e.state.cash, worth + payout, accuracy: 1, "winding up pays the quoted amount once")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "gaps: \(Ledger.gaps(e.state))")
        let flowAtEnd = e.state.businessFlow(id)
        for _ in 0..<8 { e.nextDay() }
        XCTAssertEqual(e.state.businessFlow(id), flowAtEnd, accuracy: 0.01, "nothing is paid or received by a dead company afterwards")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testClosingMidWeekKeepsTheCompany() throws {
        var (e, id) = try game()
        midWeek(&e, day: 3)
        XCTAssertEqual(e.closeCompany(companyID: id, weeks: 3), .ok)
        XCTAssertGreaterThan(try e.state.cash.magnitude, -1)
        for _ in 0..<8 { e.nextDay() }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "gaps: \(Ledger.gaps(e.state))")
        XCTAssertNotNil(e.state.company(id))
    }

    func testCompanyFiguresAgreeAcrossScreens() throws {
        var (e, id) = try game()
        _ = e.takeLoan(kind: "cons", amount: 2_000_000, termMonths: 36)
        for _ in 0..<(7 * 20) { e.nextDay() }
        let co = try XCTUnwrap(e.state.company(id))
        let health = e.companyHealth(co)
        let debts = CompanyFigures.debts(co, bills: e.state.bills)
        XCTAssertEqual(health.debt, debts, accuracy: 0.5)
        XCTAssertEqual(health.value, Valuation.companyValue(co, state: e.state, trades: e.data.catalog), accuracy: 0.5)
        XCTAssertEqual(health.weeklyCost, e.context.weeklyCost(co, e.state), accuracy: 0.01)
        let overview = e.financeOverview(companyID: id)
        XCTAssertEqual(overview.taxesOwed, e.state.bills.owed("tax", by: co.id), accuracy: 0.5)
        let hist = co.activityHistory.suffix(12)
        XCTAssertEqual(health.profitTTM, hist.reduce(0) { $0 + $1.profit }, accuracy: 0.5)
        XCTAssertEqual(health.revenueTTM, hist.reduce(0) { $0 + $1.revenue }, accuracy: 0.5)
    }

    func testNetWorthAgreesWithItsParts() throws {
        var (e, id) = try game()
        for _ in 0..<(7 * 10) { e.nextDay() }
        let nw = e.netWorth
        XCTAssertEqual(nw.total, nw.totalAssets - nw.debt - nw.pendingTax, accuracy: 0.01)
        XCTAssertEqual(nw.debt, Banking.totalDebt(e.state), accuracy: 0.5, "one account: every loan, personal or a company's, is debt")
        XCTAssertEqual(nw.personal, e.state.accountBalance, accuracy: 0.01, "your account is the one pooled balance")
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(nw.companies, Valuation.valueBeforeLoans(co, state: e.state, trades: e.data.catalog) * co.ownership / 100, accuracy: 1,
                       "companies count before their loans, which are in the debt")
    }
}
