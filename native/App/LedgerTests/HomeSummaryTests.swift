import XCTest
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class HomeSummaryTests: XCTestCase {
    func testNothingButTheCardBeforeTheFirstRefresh() {
        XCTAssertFalse(HomeSummary.placeholder.isReady)
    }

    func testTroubleCompanyMovesUp() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let live: [Int] = e.state.companies.indices.filter { e.state.companies[$0].status.isLive }
        XCTAssertGreaterThanOrEqual(live.count, 2)
        guard live.count >= 2 else { return }
        let last: Int = try XCTUnwrap(live.last)
        let troubled: Int = e.state.companies[last].id
        e.update { (s: inout GameState, _, _) -> Void in
            var alert = Message(raw: [:])
            alert.id = 99_001
            alert.companyID = troubled
            alert.title = "Cash is running out"
            alert.status = "open"
            alert.isAlert = true
            s.messages.append(alert)
        }
        let s = HomeSummary.make(e, cards: [], seasonReady: 0)
        XCTAssertEqual(s.companies.first?.id, troubled)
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

    func testBusinessCardsAddUpToTheHomeFigureForTheLastSevenDays() throws {
        var e = try GameEngine.showcase(wealthy: false)
        for _ in 0..<9 {
            let home = HomeSummary.make(e, cards: [], seasonReady: 0).profit.of(.week).total
            let cards: Double = e.state.liveCompanies.reduce(0) { (sum: Double, co: Company) -> Double in
                sum + HomeSummary.makeCompany(co, e, cards: []).weekProfit
            }
            XCTAssertEqual(cards, home, accuracy: 0.01)
            _ = e.nextDay()
        }
        XCTAssertEqual(HomeProfitRange.week.caption, "Last 7 days")
        XCTAssertEqual(HomeProfitRange.week.heading, "Profit, last 7 days")
    }

    func testCardShowsFourStableDigitsAndTheMonthChange() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let a = HomeSummary.make(e, cards: [], seasonReady: 0)
        let b = HomeSummary.make(e, cards: [], seasonReady: 0)
        XCTAssertEqual(a.card.digits.count, 4)
        XCTAssertTrue(a.card.digits.allSatisfy(\.isNumber))
        XCTAssertEqual(a.card.digits, b.card.digits)
        XCTAssertNotNil(a.card.change)
        XCTAssertEqual(a.card.change, e.netWorthChange(days: ChangeWords.days)?.amount)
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
        XCTAssertEqual(n.card.changeMonth, e.netWorthChange(days: 30)?.amount)
        XCTAssertFalse(n.card.spoken.contains(e.homeCurrency.country.currencyCode))
    }

    func testHomeNetWorthIsTheLiveNetWorthTheProfileShows() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let n = HomeSummary.makeNetWorth(e, liveCount: 1)
        XCTAssertEqual(n.card.amount, e.netWorth.total, accuracy: 0.01)
        XCTAssertEqual(n.card.amount, e.shownLeaderboardRow(playerID: "me").netWorth, accuracy: 0.01)
    }

    func testCountWordsFollowTheCount() {
        XCTAssertEqual(1.noun("customer"), "customer")
        XCTAssertEqual(2.noun("customer"), "customers")
        XCTAssertEqual(1.countText("candidate"), "1 candidate")
    }
}
