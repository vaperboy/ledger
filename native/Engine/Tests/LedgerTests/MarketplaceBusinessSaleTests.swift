import XCTest
import GameCore
import Finance
import PlayerMarket
@testable import Businesses
@testable import Events
@testable import Simulation

final class MarketplaceBusinessSaleTests: XCTestCase {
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

    private func weeks(_ e: inout GameEngine, _ n: Int, until: (GameEngine) -> Bool) {
        for _ in 0..<(n * 7) {
            e.nextDay()
            if until(e) { return }
        }
    }

    func testAComputerBuyerBuysAFairlyPricedBusinessFromMarketplaceAndThePlayerIsPaid() throws {
        var (e, id) = try shop()
        let value = worth(e, id)
        let reference = try XCTUnwrap(e.businessMarketPrice(companyID: id))
        let price = min(reference * 2, value * 0.5)
        guard price >= reference * 0.5 else { throw XCTSkip("the market band does not reach half of the company's value") }
        let listed = e.listBusinessForSale(companyID: id, price: price)
        XCTAssertNotNil(listed.listingID, "\(listed)")
        let cash0 = e.state.cash
        weeks(&e, 30) { $0.state.company(id)?.status == .sold }
        XCTAssertEqual(e.state.company(id)?.status, .sold, "a computer buyer bid on a business priced below its value")
        XCTAssertGreaterThan(e.state.cash, cash0)
        XCTAssertFalse(e.isListedInMarketplace(companyID: id))
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        XCTAssertNil(e.state.rest[StateKey.saleListings], "no old sale record is made")
    }

    func testAComputerBuyerNeverPaysMoreThanTheFairShareOfWhatTheBusinessIsWorth() {
        XCTAssertFalse(BusinessBids.takes(price: 2_000_000, worth: 1_000_000, draw: 1), "double the value is never taken")
        XCTAssertFalse(BusinessBids.takes(price: 1_250_000, worth: 1_000_000, draw: 1))
        XCTAssertTrue(BusinessBids.takes(price: 800_000, worth: 1_000_000, draw: 0))
        XCTAssertFalse(BusinessBids.takes(price: 900_000, worth: 1_000_000, draw: 0), "a cautious buyer wants a discount")
        XCTAssertTrue(BusinessBids.takes(price: 900_000, worth: 1_000_000, draw: 1))
        for odd in [Double.nan, .infinity, -1, 0] { XCTAssertFalse(BusinessBids.takes(price: odd, worth: 1_000_000, draw: 0.5)) }
    }

    func testABuyerNeverBidsOnTheFirstWeekOfAListing() throws {
        var (e, id) = try shop()
        let reference = try XCTUnwrap(e.businessMarketPrice(companyID: id))
        XCTAssertNotNil(e.listBusinessForSale(companyID: id, price: reference * 0.5).listingID)
        weeks(&e, 1) { _ in false }
        XCTAssertEqual(e.state.company(id)?.status, .open, "the first days belong to real players")
    }

    func testAManagerWhoPutsTheBusinessUpForSaleListsItInMarketplaceNotInTheOldList() throws {
        var (e, id) = try shop()
        var asked = false
        e.update { s, _, _ in asked = SaleListings.request(&s, companyID: id) }
        XCTAssertTrue(asked)
        weeks(&e, 2) { $0.isListedInMarketplace(companyID: id) }
        XCTAssertTrue(e.isListedInMarketplace(companyID: id), "the manager's listing is a Marketplace listing")
        XCTAssertNil(e.state.rest[StateKey.saleListings])
        XCTAssertNil(e.state.rest[StateKey.listingRequests])
    }

    func testACompanyThatOtherOwnersHoldPartOfCannotBeListedWhole() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].ownership = 70 }
        let r = e.listBusinessForSale(companyID: id, price: 1)
        guard case .refused(let why) = r else { return XCTFail("listed with other owners") }
        XCTAssertTrue(why.contains("Other owners"), why)
    }

    func testTheOldSaleEntriesAreGoneFromTheEngine() throws {
        let (e, id) = try shop()
        XCTAssertTrue(CompanySale.canSell(e.state, companyID: id))
        XCTAssertNil(e.state.rest[StateKey.saleListings])
    }
}
