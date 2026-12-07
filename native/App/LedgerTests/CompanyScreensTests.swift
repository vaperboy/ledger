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

    func testDashboardLeadsWithTheEnginesDayProfit() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let live: [Company] = e.state.liveCompanies.filter { $0.status == .open }
        XCTAssertFalse(live.isEmpty)
        for co in live {
            let s = CompanyDashboardSummary.make(e, companyID: co.id)
            let kept: [Double] = e.companyDayProfits(companyID: co.id)
            XCTAssertEqual(s.today, kept.last, co.name)
            XCTAssertLessThanOrEqual(s.week.count, 7, co.name)
            XCTAssertEqual(s.week, Array(kept.suffix(7)), co.name)
            XCTAssertLessThanOrEqual(s.sellers.count, 3, co.name)
            XCTAssertEqual(s.sellers.map(\.weeklyRevenue), s.sellers.map(\.weeklyRevenue).sorted(by: >), co.name)
        }
    }

    func testDashboardIsTheFirstTab() throws {
        let e = try freshCafe()
        let co = try XCTUnwrap(e.state.companies.first)
        XCTAssertEqual(CompanyDetailView.tabs(co, e).first, .dashboard)
        XCTAssertEqual(CompanyTab.dashboard.id, "dashboard")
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
