import XCTest
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class HomeSummaryTests: XCTestCase {
    func testNothingButTheCardBeforeTheFirstRefresh() {
        XCTAssertFalse(HomeSummary.placeholder.isReady)
        XCTAssertTrue(HomeSummary.placeholder.recent.isEmpty)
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
    }

    func testHomeShowsAtMostFourCompanies() {
        XCTAssertEqual(HomeSummary.maxCompanies, 4)
    }

    func testProfitLineEndsOnThePeriodSoFar() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let s = HomeSummary.make(e, cards: [], seasonReady: 0)
        for range in HomeProfitRange.allCases {
            let series = s.profit.of(range)
            XCTAssertEqual(series.points.last, series.total)
            XCTAssertLessThanOrEqual(series.points.count, range.shown)
            XCTAssertEqual(series.points.count - 1, min(e.reports(range.kind).count, range.shown - 1))
        }
    }

    func testRecentIsCappedAndMoneyRowsCarryAmounts() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let s = HomeSummary.make(e, cards: [], seasonReady: 0)
        XCTAssertLessThanOrEqual(s.recent.count, HomeSummary.maxRecent)
        XCTAssertEqual(Set(s.recent.map(\.id)).count, s.recent.count)
        for item in s.recent {
            if case .message = item.target { XCTAssertNil(item.amount) } else { XCTAssertNotNil(item.amount) }
            XCTAssertTrue(item.subtitle.contains(" \u{00B7} "))
        }
        let orders: [Int] = s.recent.map(\.order)
        XCTAssertEqual(orders, orders.sorted(by: >))
    }

    func testCardShowsFourStableDigitsAndTheMonthChange() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let a = HomeSummary.make(e, cards: [], seasonReady: 0)
        let b = HomeSummary.make(e, cards: [], seasonReady: 0)
        XCTAssertEqual(a.card.digits.count, 4)
        XCTAssertTrue(a.card.digits.allSatisfy(\.isNumber))
        XCTAssertEqual(a.card.digits, b.card.digits)
        let series: [Double] = e.netWorthSeries(days: 30)
        XCTAssertEqual(a.card.change, series.count >= 2 ? (series.last ?? 0) - (series.first ?? 0) : nil)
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
