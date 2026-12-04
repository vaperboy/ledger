import XCTest
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class CompanyScreensTests: XCTestCase {
    private func freshCafe() throws -> GameEngine {
        try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .fresh, tradeID: "cafe", tutorial: true)
    }

    func testOverviewLeavesTheStatsFiguresToStats() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let live: [Company] = e.state.liveCompanies
        XCTAssertFalse(live.isEmpty)
        for co in live {
            let s = CompanyOverviewSummary.make(e, companyID: co.id)
            XCTAssertTrue(s.tiles.allSatisfy { $0.label == "Cash lasts" }, "\(co.name): \(s.tiles.map(\.label))")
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
