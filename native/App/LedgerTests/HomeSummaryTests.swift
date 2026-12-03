import XCTest
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class HomeSummaryTests: XCTestCase {
    private func company(_ id: Int, attention: Int = 0, profit: Double = 0) -> CompanyCardSummary {
        CompanyCardSummary(
            id: id, name: "Company \(id)", kindLine: "Bakery · London", picture: .file("premises"), crest: .file("logo"),
            status: .ok, statusText: "Healthy", weekProfit: profit, weekProfitSpoken: "", currency: MBSample.currency,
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
        XCTAssertEqual(s.makeGrid().map(\.id), ["networth", "companies", "decision.9", "goals"])
    }

    func testTroubleCompanyMovesUp() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let live: [Int] = e.state.companies.indices.filter { e.state.companies[$0].status.isLive }
        try XCTSkipIf(live.count < 2)
        let last: Int = try XCTUnwrap(live.last)
        e.update { (s: inout GameState, _, _) -> Void in s.companies[last].raw["cash"] = .number(-500) }
        let troubled: Int = e.state.companies[last].id
        let s = HomeSummary.make(e, cards: [], seasonReady: 0)
        XCTAssertEqual(s.companies.first?.id, troubled)
        XCTAssertEqual(s.grid.filter { $0.id == "companies" }.count, 1)
    }

    func testCompaniesShareOneGridItem() {
        var s = HomeSummary.placeholder
        s.companies = (1...10).map { company($0) }
        XCTAssertEqual(HomeSummary.maxCompanies, 6)
        XCTAssertEqual(s.makeGrid().filter { $0.id == "companies" }.count, 1)
    }

    func testOnlyOneDecisionReachesHome() {
        var s = HomeSummary.placeholder
        s.decisions = [decision(1)]
        s.moreDecisions = 3
        XCTAssertEqual(s.makeGrid().map(\.id), ["networth", "companies", "decision.1", "decisions.more", "goals"])
    }

    func testNetWorthChangeUsesCurrencyStyle() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let n = HomeSummary.makeNetWorth(e, liveCount: 1)
        XCTAssertEqual(n.card.changeMonth, n.series.count >= 2 ? n.change : nil)
        XCTAssertFalse(n.changeText.contains(n.currencyCode))
    }
}
