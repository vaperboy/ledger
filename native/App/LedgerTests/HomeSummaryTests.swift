import XCTest
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class HomeSummaryTests: XCTestCase {
    private func company(_ id: Int, attention: Int = 0, profit: Double = 0) -> CompanyCardSummary {
        CompanyCardSummary(
            id: id, name: "Company \(id)", kindLine: "Bakery · London", picture: .file("premises"), crest: .file("logo"),
            status: .ok, statusText: "Healthy", weekProfit: profit, weekProfitSpoken: "", currencyCode: "GBP",
            spark: [], attention: attention, isOpen: true, reason: "")
    }

    private func decision(_ id: Int) -> DecisionCardSummary {
        DecisionCardSummary(
            id: id, sender: "Maria Lopez", role: "shop manager", face: nil, companyName: nil, companyID: 0,
            question: "Repair the freezer?", expiry: nil, expiryText: "", isStrategic: false, isQuiet: false,
            talkID: "decision.\(id)", look: .plain)
    }

    func testOrderFollowsDesign() {
        var s = HomeSummary.placeholder
        s.decisions = [decision(9)]
        s.companies = [company(1), company(2)]
        s.goal = GoalCardSummary(label: "Goal", title: "Open a second shop", ready: false, count: 0, tab: nil, focus: nil)
        XCTAssertEqual(s.makeGrid().map(\.id), ["networth", "networth.chart", "decision.9", "week", "company.1", "company.2", "goal"])
    }

    func testTroubleCompanyGrowsAndMovesUp() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let live: [Int] = e.state.companies.indices.filter { e.state.companies[$0].status.isLive }
        try XCTSkipIf(live.count < 2)
        let last: Int = try XCTUnwrap(live.last)
        e.update { (s: inout GameState, _, _) -> Void in s.companies[last].raw["cash"] = .number(-500) }
        let troubled: Int = e.state.companies[last].id
        let s = HomeSummary.make(e, cards: [], seasonReady: 0)
        XCTAssertEqual(s.companies.first?.id, troubled)
        let item = try XCTUnwrap(s.grid.first { $0.id == "company.\(troubled)" })
        XCTAssertEqual(item.kind, .wide)
        let firstCompany = try XCTUnwrap(s.grid.firstIndex { $0.id.hasPrefix("company.") })
        XCTAssertEqual(s.grid[firstCompany].id, "company.\(troubled)")
    }

    func testAtMostTwoWide() {
        var s = HomeSummary.placeholder
        s.companies = (1...4).map { company($0, attention: 60) }
        XCTAssertEqual(s.makeGrid().filter { $0.kind == .wide }.count, 2)
    }

    func testMoreThanEightCompaniesCollapse() {
        var s = HomeSummary.placeholder
        s.companies = (1...10).map { company($0) }
        let grid = s.makeGrid()
        XCTAssertEqual(grid.filter { $0.id.hasPrefix("company.") }.count, 7)
        XCTAssertEqual(grid.last { $0.id == "companies.all" }?.span, .half)
    }
}
