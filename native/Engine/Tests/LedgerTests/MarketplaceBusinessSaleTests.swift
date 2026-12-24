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
            s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: 60_000, profit: 9_000) }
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

    func testNoLocalBuyerTakesAListedBusinessOnlyTheServerDoes() throws {
        var (e, id) = try shop()
        let reference = try XCTUnwrap(e.businessMarketPrice(companyID: id))
        XCTAssertNotNil(e.listBusinessForSale(companyID: id, price: reference * 0.5).listingID)
        weeks(&e, 8) { _ in false }
        XCTAssertEqual(e.state.company(id)?.status, .open)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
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
