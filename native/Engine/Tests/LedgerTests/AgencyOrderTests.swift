import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class AgencyOrderTests: XCTestCase {
    private func cafeAndAgency() throws -> (GameEngine, Int, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        let agency = ScenarioTests.start(&e, "mktg")
        ScenarioTests.play(&e, days: 7 * 6)
        return (e, id, agency)
    }

    private func brief(_ e: GameEngine, _ id: Int) throws -> Agencies.Brief {
        Agencies.Brief(goal: .newCustomers, crowd: .offices, budget: try XCTUnwrap(e.agencyBudgets(companyID: id).last))
    }

    private func bid(_ price: Double, quality: Double = 80) -> Agencies.Bid {
        Agencies.Bid(id: "7c3b0000-0000-0000-0000-000000000001", agency: "North Ads", nerve: .mixed, price: price, quality: quality, rating: 4.5, ratings: 2)
    }

    private func settlement(_ kind: String, _ amount: Double, company: Int, id: String) -> OnlineSettlement {
        OnlineSettlement(id: id, amount: kind == "agency_hold" ? -amount : amount, currency: "NOK", kind: kind, companyKey: "own.\(company)",
                         meta: .object(["amount": .number(amount), "name": .string("North Ads")]))
    }

    func testNobodySeesTheirOwnAgency() throws {
        let (e, id, agency) = try cafeAndAgency()
        let offers = e.agencyOffers(companyID: id, brief: try brief(e, id))
        XCTAssertFalse(offers.contains { $0.ownCompanyID == agency || $0.agency == e.state.company(agency)?.name })
        XCTAssertEqual(e.agencyListings().map(\.key), ["own.\(agency)"])
        XCTAssertNil(e.agencyListings().first?.listing)
    }

    func testAnOfferSetAheadNeverPromisesMoreThanTheTeamCanDo() throws {
        var (e, _, agency) = try cafeAndAgency()
        let most = e.agencyCapacity(agencyID: agency)
        XCTAssertGreaterThanOrEqual(most, 1)
        let good = Agencies.Listing(nerve: .mixed, price: 5_000, jobs: most)
        XCTAssertEqual(e.setAgencyListing(agencyID: agency, listing: good), .done)
        XCTAssertEqual(e.agencyListing(agencyID: agency), good)
        XCTAssertEqual(e.agencyListings().first?.listing, good)
        if case .refused = e.setAgencyListing(agencyID: agency, listing: Agencies.Listing(nerve: .safe, price: 5_000, jobs: most + 1)) {} else { XCTFail("more jobs than the team can do") }
        if case .refused = e.setAgencyListing(agencyID: agency, listing: Agencies.Listing(nerve: .safe, price: 0, jobs: 1)) {} else { XCTFail("a price is needed") }
        XCTAssertEqual(e.agencyListing(agencyID: agency), good)
        let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertEqual(back.company(agency).flatMap { Agencies.listing($0) }, good)
        XCTAssertEqual(e.setAgencyListing(agencyID: agency, listing: nil), .done)
        XCTAssertNil(e.agencyListing(agencyID: agency))
    }

    func testPlayerAgenciesComeFirstAndTheShopFillsTheRest() throws {
        let (e, id, _) = try cafeAndAgency()
        let b = try brief(e, id)
        let shop = e.agencyOffers(companyID: id, brief: b)
        let player = try XCTUnwrap(e.agencyOffer(companyID: id, brief: b, bid: bid(b.budget * 0.8), slot: 0))
        let all = Agencies.filled(shop: shop, players: [player])
        XCTAssertEqual(all.map(\.agency), ["North Ads", Agencies.printShop, Agencies.printShop])
        XCTAssertEqual(all.map(\.id), [0, 1, 2])
        XCTAssertEqual(Set(all.map(\.nerve)).count, 3)
        XCTAssertEqual(Agencies.filled(shop: shop, players: [player, player, player, player]).map(\.agency), Array(repeating: "North Ads", count: 3))
    }

    func testTheShopsExtraIsPaidOnceAtTheStart() throws {
        var (e, id, _) = try cafeAndAgency()
        let b = try brief(e, id)
        let offer = e.agencyOffers(companyID: id, brief: b)[0]
        let cash = e.state.cash
        XCTAssertEqual(e.launchCampaign(companyID: id, brief: b, offer: offer), .done)
        XCTAssertEqual(e.state.cash, cash - offer.surcharge, accuracy: 0.01)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testBetterAgenciesCostMoreAndNeverMoreThanTheBudget() {
        XCTAssertLessThan(Agencies.priceShare(.safe, quality: 20), Agencies.priceShare(.safe, quality: 90))
        XCTAssertEqual(Agencies.priceShare(.risky, quality: 100), 1)
    }

    func testAPlayersBidBecomesAnOfferAtItsPrice() throws {
        let (e, id, _) = try cafeAndAgency()
        let b = try brief(e, id)
        let offer = try XCTUnwrap(e.agencyOffer(companyID: id, brief: b, bid: bid(b.budget * 0.8), slot: 1))
        XCTAssertEqual(offer.orderID, bid(1).id)
        XCTAssertEqual(offer.price, b.budget * 0.8)
        XCTAssertEqual(offer.agency, "North Ads")
        XCTAssertFalse(offer.channels.isEmpty)
    }

    func testAPrepaidCampaignIsNotChargedASecondTime() throws {
        var (paid, id, _) = try cafeAndAgency()
        var free = paid
        let b = try brief(paid, id)
        let offer = try XCTUnwrap(paid.agencyOffer(companyID: id, brief: b, bid: bid(b.budget), slot: 0))
        var local = offer
        local.orderID = nil
        XCTAssertEqual(free.launchCampaign(companyID: id, brief: b, offer: offer), .done)
        XCTAssertEqual(paid.launchCampaign(companyID: id, brief: b, offer: local), .done)
        ScenarioTests.play(&free, days: 7)
        ScenarioTests.play(&paid, days: 7)
        XCTAssertGreaterThan(free.state.cash - free.state.bills.totalOwed, paid.state.cash - paid.state.bills.totalOwed)
        XCTAssertGreaterThan(try XCTUnwrap(free.agencyCampaign(companyID: id)).spent, 0)
        XCTAssertTrue(Ledger.gaps(free.state).isEmpty)
    }

    func testTheFeeIsIncomeForTheAgencyOnce() throws {
        var (e, _, agency) = try cafeAndAgency()
        let cash = e.state.cash
        let item = settlement("agency_fee", 10_000, company: agency, id: "a1")
        _ = e.bookOnlineSettlements([item])
        _ = e.bookOnlineSettlements([item])
        XCTAssertEqual(e.state.cash, cash + 10_000, accuracy: 0.01)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testMoneyHeldAndReleasedEndsWhereItStarted() throws {
        var (e, id, _) = try cafeAndAgency()
        let cash = e.state.cash
        _ = e.bookOnlineSettlements([settlement("agency_hold", 8_000, company: id, id: "h1")])
        XCTAssertEqual(e.state.cash, cash - 8_000, accuracy: 0.01)
        _ = e.bookOnlineSettlements([settlement("agency_release", 8_000, company: id, id: "r1")])
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAnAgencyFromAnOldSaveIsRatedOnceAfterTheCampaign() throws {
        var (e, id, agency) = try cafeAndAgency()
        let b = try brief(e, id)
        var old = e.agencyOffers(companyID: id, brief: b)[0]
        old.ownCompanyID = agency
        e.launchCampaign(companyID: id, brief: b, offer: old)
        XCTAssertFalse(e.rateCampaign(companyID: id, stars: 5))
        e.stopCampaign(companyID: id)
        let before = try XCTUnwrap(e.state.company(agency)).reputation
        XCTAssertTrue(e.rateCampaign(companyID: id, stars: 5))
        XCTAssertFalse(e.rateCampaign(companyID: id, stars: 1))
        XCTAssertEqual(try XCTUnwrap(e.state.company(agency)).reputation, min(100, before + 2), accuracy: 0.001)
        XCTAssertEqual(e.agencyCampaign(companyID: id)?.rating, 5)
    }
}
