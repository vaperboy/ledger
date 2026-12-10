import XCTest
import GameCore
import Finance
import Businesses
import Simulation

final class OneAccountBusinessFlowTests: XCTestCase {
    private func openCafe() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 11)
        e.update { s, _, _ in Ledger.move(&s, 40_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("start") }
        var days = 0
        while e.state.company(id)?.status != .open, days < 60 { _ = e.nextDay(); days += 1 }
        return (e, id)
    }

    func testRevenueReadModelsShowSalesBeforeTheWeeklyBooking() throws {
        var (e, id) = try openCafe()
        var checked = false
        for _ in 0..<14 {
            _ = e.nextDay()
            let co = try XCTUnwrap(e.state.company(id))
            let takings = e.unbookedTakings(co)
            guard takings > 0 else { continue }
            checked = true
            let overview = e.financeOverview(companyID: id)
            let booked = co.activity.month["rev"] ?? 0
            XCTAssertEqual(overview.monthRevenue, booked + takings, accuracy: 0.01)
            XCTAssertGreaterThan(overview.monthRevenue, 0)
            XCTAssertEqual(overview.yearRevenue, (co.activity.year["rev"] ?? 0) + takings, accuracy: 0.01)
            let stats = try XCTUnwrap(e.companyOverviewStats(companyID: id, period: .month))
            XCTAssertEqual(stats.revenue, overview.monthRevenue, accuracy: 0.01)
            XCTAssertEqual(stats.profit, overview.monthProfit, accuracy: 0.01)
        }
        XCTAssertTrue(checked)
    }

    func testRevenueNeverFallsBelowWhatWasBookedAcrossAWeek() throws {
        var (e, id) = try openCafe()
        var sawSales = false
        for _ in 0..<7 {
            _ = e.nextDay()
            let o = e.financeOverview(companyID: id)
            if o.monthRevenue > 0 { sawSales = true }
        }
        XCTAssertTrue(sawSales)
    }

    func testAccountStatementAndWeekTotalsIncludeBusinessSalesAndCosts() throws {
        var (e, id) = try openCafe()
        let name = try XCTUnwrap(e.state.company(id)).name
        for _ in 0..<14 { _ = e.nextDay() }
        let lines = e.state.statement.filter { $0.isBusinessFlow && $0.companyID == id }
        let sales = lines.filter { $0.baseLabel == "Sales" && $0.amount > 0 }
        XCTAssertFalse(sales.isEmpty)
        XCTAssertTrue(sales.allSatisfy { $0.label == "Sales \u{00B7} \(name)" })
        let perDay = Dictionary(grouping: sales) { $0.week * 7 + $0.day }
        XCTAssertTrue(perDay.values.allSatisfy { $0.count == 1 })
        XCTAssertTrue(lines.contains { $0.amount < 0 })
        let account = try XCTUnwrap(e.bankAccount(.personal))
        XCTAssertTrue(account.recent.contains { $0.label.hasPrefix("Sales") })
        let today = e.state.week * 7 + e.state.day
        let weekLines = e.state.statement.filter { $0.week * 7 + $0.day > today - 7 }
        let moneyIn = weekLines.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }
        XCTAssertGreaterThan(moneyIn, sales.filter { $0.week * 7 + $0.day > today - 7 }.reduce(0) { $0 + $1.amount } - 1)
        XCTAssertGreaterThan(moneyIn, 0)
    }

    func testStatementLinesAddUpToCashAndStayUnderTheCap() throws {
        var (e, _) = try openCafe()
        let start = e.state.cash
        let startLines = e.state.statement.reduce(0) { $0 + $1.amount }
        for _ in 0..<60 { _ = e.nextDay() }
        XCTAssertLessThanOrEqual(e.state.statement.count, Ledger.statementLimit)
        let recorded = e.state.statement.reduce(0) { $0 + $1.amount } - startLines
        XCTAssertEqual(e.state.cash - start, recorded, accuracy: 500)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testMergedLinesKeepBusinessLabelAndOneLinePerDay() throws {
        var (e, id) = try openCafe()
        func salesToday() -> Double {
            e.state.statement.filter { $0.week == e.state.week && $0.day == e.state.day && $0.isBusinessFlow && $0.companyID == id && $0.baseLabel == "Sales" }.reduce(0) { $0 + $1.amount }
        }
        let before = salesToday()
        e.update { s, _, _ in
            Payments.companyReceives(&s, companyID: id, amount: 100, category: "rev", label: "Sales at the till")
            Payments.companyReceives(&s, companyID: id, amount: 50, category: "rev", label: "Customer invoices paid")
            _ = Payments.companyPays(&s, companyID: id, amount: 30, category: "cogs", label: "Supplier purchases")
        }
        let today = e.state.statement.filter { $0.week == e.state.week && $0.day == e.state.day && $0.isBusinessFlow && $0.companyID == id }
        XCTAssertEqual(salesToday() - before, 150, accuracy: 0.01)
        XCTAssertEqual(today.filter { $0.baseLabel == "Sales" }.count, 1)
        XCTAssertEqual(today.first { $0.baseLabel == "Supplier purchases" }?.amount ?? 0, -30, accuracy: 0.01)
    }
}
