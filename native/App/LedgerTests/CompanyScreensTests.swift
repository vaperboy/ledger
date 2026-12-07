import XCTest
import GameCore
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class CompanyScreensTests: XCTestCase {
    private func freshCafe() throws -> GameEngine {
        try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .fresh, tradeID: "cafe", tutorial: true)
    }

    func testOverviewLeadsWithTodaysTakings() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let live: [Company] = e.state.liveCompanies
        XCTAssertFalse(live.isEmpty)
        for co in live {
            let s = CompanyOverviewSummary.make(e, companyID: co.id)
            let sold = DailyTrade.soldOn(co, week: e.state.week, day: e.state.day)
            XCTAssertEqual(s.takings.daily, !sold.isNull, co.name)
            XCTAssertEqual(s.takings.today, sold["r"].double, accuracy: 0.001, co.name)
            XCTAssertEqual(s.takings.lastWeek, co.lastWeekRevenue, accuracy: 0.001, co.name)
            XCTAssertEqual(s.takings.profitToday, DayAccrual.profitToday(co), accuracy: 0.001, co.name)
        }
    }

    func testTheChartWaitsForHistory() {
        XCTAssertFalse(CompanyChartSeries().hasHistory)
        XCTAssertFalse(CompanyChartSeries(cash: [10], revenue: [5], profit: [1], labels: ["Jan"]).hasHistory)
        XCTAssertTrue(CompanyChartSeries(cash: [10, 12], revenue: [], profit: [], labels: ["Jan", "Feb"]).hasHistory)
    }

    func testLockedManageCardsKnowWhatUnlocksThem() throws {
        let e = try freshCafe()
        let id: Int = try XCTUnwrap(e.state.companies.first?.id)
        let stations: [StationSummary] = ManageSummary.make(e, companyID: id).stations
        XCTAssertNotNil(stations.first { $0.id == "manage-stock" })
        XCTAssertNotNil(stations.first { $0.id == "manage-equipment" })
        for st in stations {
            XCTAssertEqual(st.icon == .lock, st.lock != nil, st.id)
        }
    }
}
