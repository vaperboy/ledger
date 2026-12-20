import XCTest
import GameCore
import Finance
import PlayerMarket
@testable import Businesses
@testable import Events
@testable import Simulation

final class PlayerBusinessSalesOnlineTests: XCTestCase {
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

    private func listWhole(_ e: inout GameEngine, _ id: Int) throws -> Int {
        let reference = try XCTUnwrap(e.businessMarketPrice(companyID: id))
        return try XCTUnwrap(e.listBusinessForSale(companyID: id, price: reference).listingID)
    }

    private func listShare(_ e: inout GameEngine, _ id: Int, percent: Int) throws -> Int {
        let band = try XCTUnwrap(e.businessShareBand(companyID: id, percent: percent))
        return try XCTUnwrap(e.listBusinessShare(companyID: id, percent: percent, price: band.referencePrice).listingID)
    }

    private func release(_ e: GameEngine, _ id: Int, offer: String, share: Double, price: Double) -> OnlineSettlement {
        OnlineSettlement(id: "rel-" + offer, amount: 0, currency: "GBP", kind: "company_release", label: "Hand over",
                         meta: .object(["offerID": .string(offer), "listingKey": .string(GameEngine.companyKey(seed: e.state.seed, companyID: id)), "buyer": "Ann",
                                        "name": "Cafe", "share": .number(share), "price": .number(price), "received": .number(price * 0.97)]))
    }

    func testAListedWholeBusinessIsOfferedToTheServerWithItsSnapshot() throws {
        var (e, id) = try shop()
        XCTAssertTrue(e.businessListingsToPublish().isEmpty)
        let listing = try listWhole(&e, id)
        let offers = e.businessListingsToPublish()
        XCTAssertEqual(offers.count, 1)
        let offer = try XCTUnwrap(offers.first)
        XCTAssertEqual(offer.localListingID, listing)
        XCTAssertEqual(offer.companyKey, "seed\(e.state.seed).C\(id)")
        XCTAssertEqual(offer.share, 1, accuracy: 0.0001)
        XCTAssertGreaterThan(offer.ask, 0)
        XCTAssertNotEqual(offer.snapshot, .null)
    }

    func testAListedShareIsOfferedWithItsPercentAndTheHoldingOnTheTable() throws {
        var (e, id) = try shop()
        _ = try listShare(&e, id, percent: 20)
        let offer = try XCTUnwrap(e.businessListingsToPublish().first)
        XCTAssertEqual(offer.share, 0.2, accuracy: 0.0001)
        XCTAssertGreaterThan(offer.ownership, 0.99)
    }

    func testAnotherPlayersBusinessAndShareAppearInMarketplaceAndBuyGoesToTheServer() throws {
        var (e, _) = try shop()
        let whole = ServerBusinessListing(id: "L1", sellerName: "Bo", name: "Bo's Bakery", tradeID: "cafe", countryCode: "UK", currency: "GBP", value: 50_000, ask: 40_000, share: 1,
                                          daysLeft: 9, snapshot: .null)
        let part = ServerBusinessListing(id: "L2", sellerName: "Cy", name: "Cy's Cafe", tradeID: "cafe", countryCode: "UK", currency: "GBP", value: 30_000, ask: 5_000, share: 0.2,
                                         daysLeft: 9, snapshot: .null)
        e.mirrorServerBusinesses([whole, part])
        let wholes = e.marketListings(kind: .wholeBusiness)
        let shares = e.marketListings(kind: .businessShare)
        let w = try XCTUnwrap(wholes.first { $0.sellerName == "Bo" })
        let s = try XCTUnwrap(shares.first { $0.sellerName == "Cy" })
        XCTAssertEqual(w.sellerKind, .player)
        XCTAssertEqual(s.sharePercent, 20)
        guard case .serverBusiness(let serverID) = e.marketBuyRoute(listingID: s.id) else { return XCTFail("a player's share is bought through the server") }
        XCTAssertEqual(serverID, "L2")
        XCTAssertEqual(e.marketBuyQuote(listingID: s.id)?.total ?? 0, e.homePrice(of: part), accuracy: 0.01)
        e.mirrorServerBusinesses([])
        XCTAssertTrue(e.marketListings(kind: .businessShare).filter { $0.sellerName == "Cy" }.isEmpty)
    }

    func testABuyerWithoutTheCashIsRefusedBeforeAnythingIsSent() throws {
        var (e, _) = try shop()
        let dear = ServerBusinessListing(id: "L9", sellerName: "Di", name: "Di's Diner", tradeID: "cafe", countryCode: "UK", currency: "GBP", value: 1, ask: e.state.cash * 3, share: 0.2,
                                         daysLeft: 9, snapshot: .null)
        e.mirrorServerBusinesses([dear])
        let row = try XCTUnwrap(e.marketListings(kind: .businessShare).first)
        XCTAssertNotNil(e.marketBuyQuote(listingID: row.id)?.refusal)
    }

    func testTheSellersDeviceReleasesAWholeBusinessWhenTheServerAsks() throws {
        var (e, id) = try shop()
        _ = try listWhole(&e, id)
        let cash0 = e.state.cash
        let item = release(e, id, offer: "o-1", share: 1, price: 40_000)
        XCTAssertEqual(e.bookOnlineSettlements([item, item]).count, 2)
        XCTAssertEqual(e.state.company(id)?.status, .sold)
        XCTAssertFalse(e.isListedInMarketplace(companyID: id))
        XCTAssertEqual(e.pendingCompanyReleases, [CompanyReleaseOutcome(offerID: "o-1", released: true)])
        XCTAssertGreaterThan(e.state.cash, cash0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        e.clearCompanyRelease("o-1")
        XCTAssertTrue(e.pendingCompanyReleases.isEmpty)
    }

    func testTheSellersDeviceReleasesAShareAndTheCapTableShrinks() throws {
        var (e, id) = try shop()
        _ = try listShare(&e, id, percent: 20)
        let own0 = try XCTUnwrap(e.state.company(id)).ownership
        let item = release(e, id, offer: "o-2", share: 0.2, price: 5_000)
        _ = e.bookOnlineSettlements([item])
        XCTAssertEqual(e.pendingCompanyReleases, [CompanyReleaseOutcome(offerID: "o-2", released: true)])
        XCTAssertEqual(try XCTUnwrap(e.state.company(id)).ownership, own0 * 0.8, accuracy: 0.5)
        XCTAssertEqual(e.state.company(id)?.status, .open)
        XCTAssertFalse(e.isShareListedInMarketplace(companyID: id))
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAReleaseForABusinessThatIsNoLongerListedIsAnsweredWithAFailure() throws {
        var (e, id) = try shop()
        let item = release(e, id, offer: "o-3", share: 1, price: 40_000)
        _ = e.bookOnlineSettlements([item])
        XCTAssertEqual(e.pendingCompanyReleases, [CompanyReleaseOutcome(offerID: "o-3", released: false)])
        XCTAssertEqual(e.state.company(id)?.status, .open)
    }

    func testABoughtShareIsRecordedOnceInTheBuyersHoldings() throws {
        var (e, _) = try shop()
        let bought = OnlineSettlement(id: "st-9", amount: 0, currency: "GBP", kind: "company_stake_purchase", label: "Bought a share",
                                      meta: .object(["offerID": "o-4", "price": 5_000, "name": "Cy's Cafe", "seller": "Cy", "share": 0.2]))
        XCTAssertEqual(e.bookOnlineSettlements([bought, bought]).count, 2)
        XCTAssertEqual(PlayerStakes.all(e.state).map { $0.company }, ["Cy's Cafe"])
    }
}
