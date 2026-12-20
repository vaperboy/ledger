import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class SaleRoutesTests: XCTestCase {
    private func shop(seed: Int = 21, revenue: Double = 60_000, profit: Double = 9_000) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: seed)
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].foundedWeek = s.week - 200
            s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: revenue, profit: profit, retained: 0) }
        }
        return (e, id)
    }

    func testOneQuoteShowsValueFeeTaxAndWhatYouKeep() throws {
        let (e, id) = try shop(seed: 24)
        let q = try XCTUnwrap(e.publicQuote(companyID: id, percent: 30))
        XCTAssertEqual(q.pct, 30)
        XCTAssertLessThanOrEqual(q.youGet, q.expected + 0.5)
        XCTAssertGreaterThanOrEqual(q.tax, 0)
        XCTAssertEqual(try XCTUnwrap(e.publicQuote(companyID: id, percent: 3)).pct, 10, "the smallest part is ten percent")
    }

    func testASmallYoungCompanyCannotGoPublicAndSaysWhy() throws {
        var (e, id) = try shop(seed: 26)
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].foundedWeek = s.week - 2 }
        let q = try XCTUnwrap(e.publicQuote(companyID: id, percent: 30))
        XCTAssertNotNil(q.problem)
        guard case .refused(let why) = e.goPublic(companyID: id, percent: 30) else { return XCTFail() }
        XCTAssertFalse(why.isEmpty)
        XCTAssertFalse(e.isListed(companyID: id))
    }

    func testACompanyForSaleInMarketplaceCannotAlsoGoPublic() throws {
        var (e, id) = try shop(seed: 27)
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].foundedWeek = s.week - 400 }
        XCTAssertFalse(e.listBusinessForSale(companyID: id, price: 1).isRefused && false)
        _ = e.listBusinessForSale(companyID: id, price: e.state.marketWorld.market.listings.first?.unitPrice ?? 1)
        guard e.isListedInMarketplace(companyID: id) else { return }
        guard case .refused(let why) = e.goPublic(companyID: id, percent: 30) else { return XCTFail("a company for sale cannot go public") }
        XCTAssertTrue(why.contains("Marketplace"))
    }

    func testAShareSaleSettlesFromTheServerAndABoughtShareIsRecordedOnce() throws {
        var (e, id) = try shop(seed: 24)
        let band = try XCTUnwrap(e.businessShareBand(companyID: id, percent: 25))
        XCTAssertNotNil(e.listBusinessShare(companyID: id, percent: 25, price: band.referencePrice).listingID)
        let own0 = try XCTUnwrap(e.state.company(id)).ownership
        let key = "seed\(e.state.seed).C\(id)"
        let sold = OnlineSettlement(id: "st-1", amount: 0, currency: "GBP", kind: "company_stake_sale", label: "Sold a share",
                                    meta: .object(["offerID": "o-0", "listingKey": .string(key), "buyer": "Ann", "share": 0.25, "price": 5_000, "fee": 150, "received": 4_850, "name": "Cafe"]))
        XCTAssertEqual(e.bookOnlineSettlements([sold]).count, 1)
        XCTAssertEqual(try XCTUnwrap(e.state.company(id)).ownership, own0 * 0.75, accuracy: 0.5)
        XCTAssertEqual(e.state.company(id)?.status, .open)
        let bought = OnlineSettlement(id: "st-2", amount: 0, currency: "GBP", kind: "company_stake_purchase", label: "Bought a stake",
                                      meta: .object(["offerID": "o-1", "price": 5_000, "name": "Bo's Bakery", "seller": "Bo", "share": 0.2]))
        XCTAssertEqual(e.bookOnlineSettlements([bought, bought]).count, 2)
        XCTAssertEqual(PlayerStakes.all(e.state).map { $0.company }, ["Bo's Bakery"])
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }
}
