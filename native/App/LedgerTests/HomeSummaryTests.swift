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

    func testOrderFollowsDesign() {
        var s = HomeSummary.placeholder
        s.companies = [company(1), company(2)]
        XCTAssertEqual(s.makeGrid().map(\.id), ["networth", "companies"])
    }

    func testTroubleCompanyMovesUp() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let live: [Int] = e.state.companies.indices.filter { e.state.companies[$0].status.isLive }
        XCTAssertGreaterThanOrEqual(live.count, 2)
        guard live.count >= 2 else { return }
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
        XCTAssertEqual(HomeSummary.maxCompanies, 3)
        XCTAssertEqual(s.makeGrid().filter { $0.id == "companies" }.count, 1)
    }

    func testHomeHoldsOnlyTheHeroAndTheCompanies() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let s = HomeSummary.make(e, cards: [], seasonReady: 0)
        XCTAssertEqual(s.grid.map(\.id), ["networth", "companies"])
    }

    func testCompanyRowsCarryTheirLogo() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let s = HomeSummary.make(e, cards: [], seasonReady: 0)
        for c in s.companies {
            let id = c.id
            let company = try XCTUnwrap(e.state.company(id))
            XCTAssertEqual(c.crest, TradeArt.crest(logoID: e.companyLogoID(companyID: id), tradeID: company.type))
        }
    }

    func testNetWorthChangeUsesCurrencyStyle() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let n = HomeSummary.makeNetWorth(e, liveCount: 1)
        XCTAssertEqual(n.card.changeMonth, n.hasChange ? n.change : nil)
        XCTAssertFalse(n.changeText.contains(n.currencyCode))
    }
}
