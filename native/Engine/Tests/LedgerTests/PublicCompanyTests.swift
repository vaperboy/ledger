import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class PublicCompanyTests: XCTestCase {
    private func bigCompany() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5, story: .fresh, tradeID: "kiosk")
        let id = e.state.companies[0].id
        e.update { s, _, _ in
            Ledger.move(&s, 5_000_000, why: "Test funds")
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].foundedWeek = s.week - 200
            s.companies[i].openedWeek = s.week - 200
            s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: 40_000_000, profit: 12_000_000) }
        }
        return (e, id)
    }

    private func quarterDay(_ e: inout GameEngine, id: Int) {
        e.update { s, d, c in
            var b = ExchangeBook(s)
            b.instruments[PublicExchange.id(of: id)]?.listedDay = PublicExchange.today(s) - ExchangeRules.quarterDays
            b.write(to: &s)
            PublicCompany.results(&s, data: d, context: c)
        }
    }

    func testThePageReadsMatchTheRules() throws {
        var (e, id) = try bigCompany()
        XCTAssertEqual(e.goingPublicMinimum, PublicCompany.listingMinimum(e.state, e.context))
        XCTAssertTrue(e.exchangePriceHistory(companyID: id).isEmpty)
        let half = e.dividendPreview(companyID: id, policy: "mid")
        XCTAssertEqual(half.profit, 36_000_000)
        XCTAssertEqual(half.paid, 18_000_000)
        XCTAssertEqual(e.dividendPreview(companyID: id, policy: "none").paid, 0)
        XCTAssertEqual(e.goPublic(companyID: id, percent: 30), .started)
        XCTAssertEqual(e.exchangePriceHistory(companyID: id).count, 1)
        XCTAssertEqual(e.exchangeDividendPerShare(companyID: id), 0)
    }

    func testShareEventsAreKeptDatedAndCapped() throws {
        var (e, id) = try bigCompany()
        XCTAssertTrue(e.shareEvents(companyID: id).isEmpty)
        XCTAssertEqual(e.goPublic(companyID: id, percent: 30), .started)
        let first = try XCTUnwrap(e.shareEvents(companyID: id).first)
        XCTAssertEqual(first.kind, .youSold)
        XCTAssertEqual(first.name, PublicCompany.investors)
        XCTAssertEqual(first.percent, 30, accuracy: 0.01)
        XCTAssertGreaterThan(first.amount, 0)
        e.update { s, _, _ in Ledger.move(&s, 5_000_000_000, why: "Test funds") }
        XCTAssertTrue(e.buyBackStake(companyID: id, holder: PublicCompany.investors))
        XCTAssertEqual(e.shareEvents(companyID: id).first?.kind, .boughtBack)
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            for n in 0..<40 { ShareLog.add(&s, i, .youSold, name: "Buyer \(n)", percent: 1, amount: 1) }
        }
        XCTAssertEqual(e.shareEvents(companyID: id).count, ShareLog.kept)
        XCTAssertEqual(e.shareEvents(companyID: id).first?.name, "Buyer 39")
    }

    func testPriceDaysSkipWeekendsAndStartAtTheListing() {
        let inst = ExchangeInstrument(id: "co:1", name: "A", kind: "own", shares: 10, nav: 1, close: 1, previousClose: 1, closeDay: 14, listedDay: 10,
                                      companyID: 1, volume: 0, dividendDay: -1, dividendPerShare: 0, halted: false, history: [1, 2, 3])
        XCTAssertEqual(PublicExchange.historyDays(inst), [10, 11, 14])
    }

    func testGoingPublicSellsAStakeAtADiscountAndKeepsControl() throws {
        var (e, id) = try bigCompany()
        let q = try XCTUnwrap(e.publicQuote(companyID: id, percent: 30))
        XCTAssertNil(q.problem, q.problem ?? "")
        let o = try XCTUnwrap(PublicCompany.offering(e.state, companyID: id, pct: 30, data: e.data, context: e.context))
        XCTAssertEqual(o.offerPrice / o.sharePrice, 1 - PublicCompany.discount, accuracy: 0.001)
        let cash0 = e.state.cash
        XCTAssertEqual(e.goPublic(companyID: id, percent: 30), .started)
        XCTAssertTrue(e.isListed(companyID: id))
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.ownership, 70, accuracy: 0.5)
        XCTAssertGreaterThan(co.ownership, PublicRules.controlAbove)
        XCTAssertEqual(e.state.cash - cash0, q.expected - q.fee, accuracy: max(5, q.expected * 0.001))
        XCTAssertEqual(Shareholders.policy(co), "none", "no dividend until the owner chooses a payout")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testOwnerCannotSellBelowAMajority() throws {
        let (e, id) = try bigCompany()
        let q = try XCTUnwrap(e.publicQuote(companyID: id, percent: 60))
        XCTAssertNotNil(q.problem)
        let ok = try XCTUnwrap(e.publicQuote(companyID: id, percent: 49))
        XCTAssertNil(ok.problem, ok.problem ?? "")
        XCTAssertGreaterThan(ok.ownershipAfter, PublicRules.controlAbove)
    }

    func testABadQuarterPostsResultsAndPushesThePriceDown() throws {
        var (e, id) = try bigCompany()
        XCTAssertEqual(e.goPublic(companyID: id, percent: 30), .started)
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            let good = (0..<9).map { ActivityMonth(monthIndex: $0, revenue: 40_000_000, profit: 12_000_000) }
            let bad = (9..<12).map { ActivityMonth(monthIndex: $0, revenue: 10_000_000, profit: -1_000_000) }
            s.companies[i].activityHistory = good + bad
        }
        let before = try XCTUnwrap(ExchangeBook(e.state).instruments[PublicExchange.id(of: id)]).sentiment
        quarterDay(&e, id: id)
        let after = try XCTUnwrap(ExchangeBook(e.state).instruments[PublicExchange.id(of: id)]).sentiment
        XCTAssertLessThan(after, before)
        let name = try XCTUnwrap(e.state.company(id)).name
        XCTAssertTrue(e.state.messages.contains { $0.title == "Quarterly results: \(name)" })
    }

    func testAGoodQuarterLiftsThePrice() throws {
        var (e, id) = try bigCompany()
        XCTAssertEqual(e.goPublic(companyID: id, percent: 30), .started)
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            let old = (0..<9).map { ActivityMonth(monthIndex: $0, revenue: 20_000_000, profit: 3_000_000) }
            let new = (9..<12).map { ActivityMonth(monthIndex: $0, revenue: 40_000_000, profit: 12_000_000) }
            s.companies[i].activityHistory = old + new
        }
        let before = try XCTUnwrap(ExchangeBook(e.state).instruments[PublicExchange.id(of: id)]).sentiment
        quarterDay(&e, id: id)
        XCTAssertGreaterThan(try XCTUnwrap(ExchangeBook(e.state).instruments[PublicExchange.id(of: id)]).sentiment, before)
    }

    func testTheBoardPaysTheDividendOncePerQuarterByThePayoutYouChose() throws {
        var (e, id) = try bigCompany()
        XCTAssertEqual(e.goPublic(companyID: id, percent: 30), .started)
        XCTAssertEqual(e.setDividendPolicy(companyID: id, policy: "mid"), .applied)
        let cash0 = e.state.cash
        quarterDay(&e, id: id)
        XCTAssertLessThan(e.state.cash, cash0, "the public's share of the dividend leaves the account")
        XCTAssertGreaterThan(e.state.stats.dividendsReceived, 0, "your own share counts as dividend income")
        var again: ExchangeDividendResult = .notListed
        e.update { s, _, _ in again = PublicExchange.declareDividend(&s, companyID: id, amount: 1000) }
        guard case .tooSoon = again else { return XCTFail("a second dividend inside the quarter: \(again)") }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testNoDividendWithoutAPayoutChoice() throws {
        var (e, id) = try bigCompany()
        XCTAssertEqual(e.goPublic(companyID: id, percent: 30), .started)
        let cash0 = e.state.cash
        quarterDay(&e, id: id)
        XCTAssertEqual(e.state.cash, cash0, accuracy: 0.5)
    }

    func testBigChangesAreRestrictedWhileTheSharesArePublic() throws {
        var (e, id) = try bigCompany()
        XCTAssertNil(PublicRules.restriction(e.state, companyID: id, change: .close))
        XCTAssertEqual(e.goPublic(companyID: id, percent: 30), .started)
        XCTAssertNotNil(PublicRules.restriction(e.state, companyID: id, change: .close))
        XCTAssertNotNil(PublicRules.restriction(e.state, companyID: id, change: .sellAssets))
        guard case .restricted = e.closeCompany(companyID: id, weeks: 4) else { return XCTFail("a listed company cannot be closed") }
        XCTAssertEqual(e.state.company(id)?.status, .open)
    }

    func testSoldStakesReduceYourShareOfTheCompanyAndItsProfit() throws {
        var (e, id) = try bigCompany()
        let before = try XCTUnwrap(e.state.company(id)).ownership
        XCTAssertEqual(e.goPublic(companyID: id, percent: 40), .started)
        let after = try XCTUnwrap(e.state.company(id)).ownership
        XCTAssertEqual(after, before * 0.6, accuracy: 0.5)
        XCTAssertGreaterThan(Shareholders.outside(try XCTUnwrap(e.state.company(id))), 39)
    }
}
