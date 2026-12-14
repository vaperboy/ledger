import XCTest
import GameCore
import Finance
import Businesses
import Events
import Simulation

final class CompanyWorthTests: XCTestCase {
    private func cafe(seed: Int = 21) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 40_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        _ = e.quickSetup(companyID: id)
        return (e, id)
    }

    private func setMonth(_ e: inout GameEngine, _ id: Int, profitPerWeek: Double) {
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            let last = s.week - 1
            let month = GameCalendar.monthIndex(week: last)
            var weeks = 0
            while last - weeks >= (s.companies[i].openedWeek ?? s.companies[i].foundedWeek), GameCalendar.monthIndex(week: last - weeks) == month { weeks += 1 }
            var b = s.companies[i].activity
            b.month = ["rev": max(0, profitPerWeek) * Double(weeks) + 1000, "oth": 1000 - min(0, profitPerWeek) * Double(weeks)]
            s.companies[i].activity = b
        }
    }

    func testFormulaIsAssetsPlusProfitTimesMultipleMinusDebts() {
        XCTAssertEqual(Valuation.worth(yearlyProfit: 100_000, multiple: 4, assets: 50_000, debts: 20_000), 430_000)
        XCTAssertEqual(Valuation.worth(yearlyProfit: -100_000, multiple: 4, assets: 50_000, debts: 20_000), 30_000, "a loss-maker is worth its things less its debts")
        XCTAssertEqual(Valuation.worth(yearlyProfit: -100_000, multiple: 4, assets: 10_000, debts: 20_000), 0, "never below nothing")
    }

    func testProfitableYoungStoreIsWorthMoreThanNothing() throws {
        var (e, id) = try cafe()
        for _ in 0..<(7 * 5) { e.nextDay() }
        let co0 = try XCTUnwrap(e.state.company(id))
        XCTAssertLessThan(co0.activityHistory.count, 3, "still a young store")
        setMonth(&e, id, profitPerWeek: 2_000)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(Valuation.recentYearlyProfit(co, week: e.state.week), 104_000, accuracy: 1, "recent weeks are annualised")
        let earnings = Valuation.earningsValue(co, state: e.state, trades: e.data.catalog)
        XCTAssertEqual(earnings, 0, "a company under 26 weeks old is worth its things only")
        let value = Valuation.companyValue(co, state: e.state, trades: e.data.catalog)
        XCTAssertGreaterThan(value, 0)
        let things = CompanyFigures.assets(co, in: e.state) - CompanyFigures.debts(co, bills: e.state.bills)
        XCTAssertEqual(value, (things + earnings).rounded(), accuracy: 1, "a young store is worth its things")
        XCTAssertEqual(CompanySale.estimatedValue(e.state, companyID: id, data: e.data), value, "the sale screen shows the same figure")
        XCTAssertEqual(e.netWorth.companies, Valuation.valueBeforeLoans(co, state: e.state, trades: e.data.catalog) * co.ownership / 100, accuracy: 1)
    }

    func testLossMakerIsWorthItsThingsLessDebts() throws {
        var (e, id) = try cafe(seed: 22)
        for _ in 0..<(7 * 5) { e.nextDay() }
        setMonth(&e, id, profitPerWeek: -3_000)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertLessThan(Valuation.recentYearlyProfit(co, week: e.state.week), 0)
        XCTAssertEqual(Valuation.earningsValue(co, state: e.state, trades: e.data.catalog), 0)
        let things = CompanyFigures.assets(co, in: e.state) - CompanyFigures.debts(co, bills: e.state.bills)
        XCTAssertEqual(Valuation.companyValue(co, state: e.state, trades: e.data.catalog), max(0, things).rounded(), accuracy: 1)
    }

    func testDebtsReduceValue() throws {
        var (e, id) = try cafe(seed: 23)
        for _ in 0..<(7 * 5) { e.nextDay() }
        setMonth(&e, id, profitPerWeek: 2_000)
        let before = Valuation.companyValue(try XCTUnwrap(e.state.company(id)), state: e.state, trades: e.data.catalog)
        let beforeLoans = Valuation.valueBeforeLoans(try XCTUnwrap(e.state.company(id)), state: e.state, trades: e.data.catalog)
        _ = e.takeLoan(kind: "cons", amount: 100_000, termMonths: 36)
        e.update { s, _, _ in
            let ref = AssetRef(kind: .building, id: s.makeID())
            try? s.holdings.add(HoldingRecord(ref: ref, owner: s.playerOwner, usedBy: id, detail: ["value": .number(1_000_000), "insured": .bool(true)]))
            if let loan = s.loans.last { s.secureLoan(loan.id, on: ref) }
        }
        let owed = e.state.debt(onAssetsOf: id)
        XCTAssertGreaterThan(owed, 0, "the loan was taken")
        let co = try XCTUnwrap(e.state.company(id))
        let after = Valuation.companyValue(co, state: e.state, trades: e.data.catalog)
        XCTAssertEqual(after, max(0, before - owed), accuracy: 1, "a company loan comes off what the company is worth")
        XCTAssertEqual(Valuation.valueBeforeLoans(co, state: e.state, trades: e.data.catalog), beforeLoans, accuracy: 1, "net worth counts the loan once, as debt")
    }

    func testListingValueUsesTheSameFormula() throws {
        var (e, id) = try cafe(seed: 24)
        for _ in 0..<(7 * 5) { e.nextDay() }
        setMonth(&e, id, profitPerWeek: 2_000)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(e.companyAskingValue(companyID: id), Valuation.companyValue(co, state: e.state, trades: e.data.catalog), accuracy: 1)
    }
}
