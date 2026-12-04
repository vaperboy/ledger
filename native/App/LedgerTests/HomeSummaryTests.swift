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

    func testOneColumnLikeBuildNine() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let s = HomeSummary.make(e, cards: [], seasonReady: 0)
        XCTAssertEqual(s.items(hasResult: false).map(\.id), ["networth", "companies", "decision"])
        XCTAssertEqual(s.items(hasResult: true).map(\.id), ["networth", "companies", "today", "decision"])
        XCTAssertTrue(s.items(hasResult: true).allSatisfy { $0.span == .full && $0.kind == .fit })
    }

    func testNothingButWorthBeforeTheFirstRefresh() {
        XCTAssertEqual(HomeSummary.placeholder.items(hasResult: true).map(\.id), ["networth"])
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
        XCTAssertEqual(s.items(hasResult: false).filter { $0.id == "companies" }.count, 1)
    }

    func testCompaniesShareOneGridItem() throws {
        var s = HomeSummary.make(try GameEngine.showcase(wealthy: false), cards: [], seasonReady: 0)
        s.companies = (1...10).map { company($0) }
        XCTAssertEqual(HomeSummary.maxCompanies, 3)
        XCTAssertEqual(s.items(hasResult: true).filter { $0.id == "companies" }.count, 1)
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
        let series: [Double] = e.netWorthSeries(days: 30)
        XCTAssertEqual(n.card.changeMonth, series.count >= 2 ? (series.last ?? 0) - (series.first ?? 0) : nil)
        XCTAssertFalse(n.card.spoken.contains(e.homeCurrency.country.currencyCode))
    }
}
