import XCTest
import GameCore
import Countries
import Finance
import PlayerMarket
@testable import Businesses
@testable import Events
@testable import Simulation

final class MoneyLoopCompanyDealsRound2Tests: XCTestCase {
    private func shop(seed: Int = 21) throws -> (GameEngine, Int) {
        var e = try MoneyLoop.rich(seed: seed, country: "UK")
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].foundedWeek = s.week - 200
            s.companies[i].openedWeek = s.week - 200
            s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: 60_000, profit: 9_000, retained: 0) }
        }
        return (e, id)
    }

    private func worth(_ e: GameEngine, _ id: Int) -> Double { CompanySale.estimatedValue(e.state, companyID: id, data: e.data) }

    private func marketReference(_ e: GameEngine, _ id: Int) throws -> Double {
        var probe = e
        guard case .refused(let text) = probe.listBusinessForSale(companyID: id, price: 1), let open = text.lastIndex(of: "("), let close = text.lastIndex(of: ")"),
              let reference = Double(text[text.index(after: open)..<close]) else { throw SetupFailure("the market gave no reference price for the business") }
        return reference
    }

    private func liveCompanies(_ e: GameEngine) -> Int { e.state.companies.filter { $0.status.isLive }.count }

    func testListingABusinessForSaleAtAnyPriceNeverPaysMoreThanItsWorthAfterEightWeeks() throws {
        let (base, id) = try shop()
        let value = worth(base, id)
        let reference = try marketReference(base, id)
        var control = base
        for _ in 0..<(7 * 8) { control.nextDay() }
        for multiple in [-1, 0, 0.1, 0.5, 1, 2, 3, 100, 1e9] {
            var e = base
            let a = MoneyLoop.book(e)
            let r = e.listBusinessForSale(companyID: id, price: reference * multiple)
            for _ in 0..<(7 * 8) { e.nextDay() }
            let b = MoneyLoop.book(e)
            XCTAssertLessThanOrEqual(b.worth, control.netWorth.total + value * 0.05, "listed at \(multiple) times its value (\(r), market price \(MoneyLoop.money(reference))): net worth is \(MoneyLoop.money(b.worth - control.netWorth.total)) above a game that did not list (value \(MoneyLoop.money(value)), start \(MoneyLoop.money(a.worth)))")
            XCTAssertFalse(b.cash.isNaN)
        }
        for price in [Double.nan, .infinity, -.infinity] {
            var e = base
            _ = e.listBusinessForSale(companyID: id, price: price)
            for _ in 0..<(7 * 8) { e.nextDay() }
            let b = MoneyLoop.book(e)
            XCTAssertTrue(b.cash.isFinite && b.worth.isFinite, "listed at \(price): cash \(b.cash) net worth \(b.worth)")
            XCTAssertLessThanOrEqual(b.worth, control.netWorth.total + value * 0.05, "listed at \(price): net worth is \(MoneyLoop.money(b.worth - control.netWorth.total)) above a game that did not list")
        }
    }

    func testListingABusinessWithdrawingAndListingAgainMovesNoMoney() throws {
        var (e, id) = try shop()
        let reference = try marketReference(e, id)
        let a = MoneyLoop.book(e)
        var ran = 0
        for _ in 0..<5 {
            let r = e.listBusinessForSale(companyID: id, price: reference)
            guard let listingID = r.listingID else { continue }
            ran += 1
            XCTAssertFalse(e.withdrawMarketListing(listingID).isRefused)
        }
        XCTAssertGreaterThan(ran, 0, "the business could not be listed, probe did not run")
        MoneyLoop.noGain("a business listed and withdrawn five times", from: a, to: MoneyLoop.book(e))
    }

    func testListedBusinessIsNotListedTwiceAndRenewalIsFree() throws {
        var (e, id) = try shop()
        let reference = try marketReference(e, id)
        let first = e.listBusinessForSale(companyID: id, price: reference)
        guard let listingID = first.listingID else { throw XCTSkip("the business could not be listed: \(first)") }
        let a = MoneyLoop.book(e)
        let second = e.listBusinessForSale(companyID: id, price: reference)
        XCTAssertTrue(second.isRefused, "the same business was listed twice: \(second)")
        for _ in 0..<5 { _ = e.renewMarketListing(listingID) }
        let b = MoneyLoop.book(e)
        XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "renewing a listing raised net worth by \(MoneyLoop.money(b.worth - a.worth))")
    }
}
