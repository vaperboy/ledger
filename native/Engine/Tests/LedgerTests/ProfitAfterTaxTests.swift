import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class ProfitAfterTaxTests: XCTestCase {
    private func taxed() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5, story: .fresh, tradeID: "bakery", companyName: "C", tutorial: false)
        let id = try XCTUnwrap(e.state.companies.first?.id)
        for _ in 0..<30 { e.nextDay() }
        return (e, id)
    }

    private func bookTax(_ e: inout GameEngine, _ id: Int, _ amount: Double) {
        e.update { s, _, _ in SharedRent.post(&s, paid: amount, kind: "tax", companyKey: "own.\(id)") }
    }

    func testEveryProfitThatStandsAloneIsAfterTax() throws {
        var (e, id) = try taxed()
        let before = try XCTUnwrap(e.businessResults(companyID: id))
        let month = e.playerMonthProfit
        let year = e.playerYearProfit
        let week = e.playerLastSevenDays.estimatedProfit
        let stats = try XCTUnwrap(e.companyOverviewStats(companyID: id, period: .month)).profit
        bookTax(&e, id, 300)
        let after = try XCTUnwrap(e.businessResults(companyID: id))
        XCTAssertEqual(after.lastSevenDays.estimatedProfit, before.lastSevenDays.estimatedProfit - 300, accuracy: 0.01)
        XCTAssertEqual(after.lastThirtyDays.estimatedProfit, before.lastThirtyDays.estimatedProfit - 300, accuracy: 0.01)
        XCTAssertEqual(after.month.estimatedProfit, before.month.estimatedProfit - 300, accuracy: 0.01)
        XCTAssertEqual(after.year.estimatedProfit, before.year.estimatedProfit - 300, accuracy: 0.01)
        XCTAssertEqual(e.playerLastSevenDays.estimatedProfit, week - 300, accuracy: 0.01)
        XCTAssertEqual(e.playerMonthProfit, month - 300, accuracy: 0.01)
        XCTAssertEqual(e.playerYearProfit, year - 300, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(e.companyOverviewStats(companyID: id, period: .month)).profit, stats - 300, accuracy: 0.01)
    }

    func testTheClosedPeriodsOnHomeAreTheSameProfitAsTheReportLine() throws {
        var (e, id) = try taxed()
        bookTax(&e, id, 300)
        for _ in 0..<14 { e.nextDay() }
        let reports = e.reports(.week)
        XCTAssertTrue(reports.contains { $0.group.pnl.tax >= 300 })
        XCTAssertEqual(e.closedProfits(.week, count: 11), reports.suffix(11).map(\.group.pnl.netProfit))
    }
}
