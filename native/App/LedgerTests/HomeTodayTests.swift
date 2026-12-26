import XCTest
import GameCore
@testable import Simulation
@testable import Ledger

@MainActor
final class HomeTodayTests: XCTestCase {
    private func played() throws -> GameEngine {
        var e = try GameEngine.showcase(wealthy: false)
        let before = e
        let out = e.nextDay()
        _ = e.dayReportKept(from: before, fresh: out.newMessages)
        return e
    }

    func testHomeHasOneFixedOrderAndNoArrange() throws {
        XCTAssertEqual(HomePart.allCases, [.shortcuts, .profit, .businesses, .offer, .today])
        let e = try played()
        let before = HomeSummary.make(e, cards: [], seasonReady: 0).parts
        UserDefaults.standard.set(Data(#"{"order":["offer","profit","businesses","shortcuts"],"hidden":["businesses"]}"#.utf8), forKey: "ledger.home.order")
        defer { UserDefaults.standard.removeObject(forKey: "ledger.home.order") }
        let after = HomeSummary.make(e, cards: [], seasonReady: 0).parts
        XCTAssertEqual(after, before)
        XCTAssertEqual(after, HomePart.allCases.filter { after.contains($0) })
        XCTAssertTrue(after.contains(.businesses))
    }

    func testTheTradingLineIsTheLastDayPlayed() throws {
        let e = try played()
        let last: Double = try XCTUnwrap(e.recentDayProfits.last)
        let line = try XCTUnwrap(HomeTodaySummary.trading(e))
        XCTAssertEqual(line.title, HomeTodaySummary.tradingTitle(last, amount: e.homeCurrency.amount(abs(last))))
    }

    func testNoTradingLineBeforeADayIsPlayed() throws {
        let e = try GameEngine.showcase(wealthy: false)
        if e.recentDayProfits.isEmpty { XCTAssertNil(HomeTodaySummary.trading(e)) }
    }

    func testBusinessCardsCarryTodayAndAReason() throws {
        let e = try played()
        let s = HomeSummary.make(e, cards: [], seasonReady: 0)
        XCTAssertFalse(s.companies.isEmpty)
        for c in s.companies {
            XCTAssertEqual(c.today, e.companyDayProfits(companyID: c.id).last)
            XCTAssertLessThanOrEqual(c.faces.count, 3)
            if !c.isOpen { XCTAssertFalse(c.reason.isEmpty) }
        }
    }

    func testMoneyInAndOutAreTheNewestDayInTheStatement() throws {
        let e = try played()
        let latest: Int = try XCTUnwrap(e.state.statement.map { $0.week * 7 + $0.day }.max())
        let day = e.state.statement.filter { $0.week * 7 + $0.day == latest }
        let today = HomeTodaySummary.make(e)
        XCTAssertEqual(today.cashIn - today.cashOut, day.reduce(0) { $0 + $1.amount }, accuracy: 0.01)
    }

    func testHomeCountsWhatNeedsYouAndNamesNothing() throws {
        let e = try played()
        let one = HomeWaitingSummary(count: 1, messageID: 7)
        XCTAssertEqual(one.title, "1 thing needs you")
        XCTAssertFalse(one.onlyJobs)
        XCTAssertTrue(HomeWaitingSummary(count: 2, jobs: 2, messageID: nil).onlyJobs)
        let s = HomeSummary.make(e, cards: [], seasonReady: 0)
        XCTAssertGreaterThanOrEqual(s.waitingDecisions?.count ?? 0, e.pendingDecisionCount)
        for m in e.needsYou { XCTAssertFalse(s.waitingDecisions?.title.contains(m.title) ?? false) }
    }

    func testTheSevenDayLineIsTheLastDaysPlayed() throws {
        let e = try played()
        let profit = HomeSummary.make(e, cards: [], seasonReady: 0).profit
        XCTAssertEqual(profit.days, Array(e.recentDayProfits.suffix(7)))
    }

    func testAnOpenOfferNeedsYouOnHome() throws {
        var e = try played()
        let company: Int = try XCTUnwrap(e.state.liveCompanies.first).id
        e.update { s, _, _ in
            let made = DayOffer(kind: .bulkOrder, companyID: company, title: "Bulk order", detail: "d", revenue: 900, cost: 300, fee: 0, saving: 0)
            DayLoop.edit(&s) { (v: inout JSONValue) -> Void in v["offer"] = DayOffers.json(made) }
        }
        let offer = try XCTUnwrap(e.dayOffer)
        XCTAssertEqual(HomeSummary.make(e, cards: [], seasonReady: 0).dayOffer?.title, "Needs you: " + offer.title)
    }
}
