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

    private func tick(_ e: inout GameEngine, weeks: Int = 1) {
        for _ in 0..<weeks { e.update { s, d, c in s.week += 1; CompanySale.weekly(&s, data: d, context: c) } }
    }

    func testAnOpenListingGetsOffersOnlyFromPlayersAndKeepsTheirName() throws {
        var (e, id) = try shop()
        XCTAssertEqual(e.startSale(companyID: id, percent: 100, method: .offers), .started)
        tick(&e, weeks: 3)
        XCTAssertTrue(try XCTUnwrap(e.saleListing(companyID: id)).offers.isEmpty, "the engine invents no buyer")
        let worth = CompanySale.estimatedValue(e.state, companyID: id, data: e.data)
        XCTAssertTrue(e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: "Bea", profileCode: "PB"), price: worth))
        let offer = try XCTUnwrap(e.saleListing(companyID: id)?.offers.first)
        XCTAssertEqual(offer.buyer, "Bea")
        XCTAssertFalse(e.state.inbox.contains { $0.body.contains("(player)") || $0.from.contains("(player)") })
    }

    func testAuctionTakesBidsOnlyFromPlayersAboveTheReserveThenHammerSellsAndBooksBalance() throws {
        var (e, id) = try shop()
        let value = CompanySale.estimatedValue(e.state, companyID: id, data: e.data)
        XCTAssertEqual(e.startSale(companyID: id, percent: 100, method: .bidding, reserve: value * 0.3), .started)
        var l = try XCTUnwrap(e.saleListing(companyID: id))
        XCTAssertEqual(l.route, "auction")
        XCTAssertEqual(l.round, 1)
        XCTAssertTrue(l.offers.isEmpty, "nobody bids on their own")
        tick(&e, weeks: 2)
        XCTAssertTrue(try XCTUnwrap(e.saleListing(companyID: id)).offers.isEmpty)
        XCTAssertFalse(e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: "Low", profileCode: "P1"), price: value * 0.1))
        XCTAssertTrue(e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: "Mid", profileCode: "P2"), price: value * 0.5))
        XCTAssertTrue(e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: "High", profileCode: "P3"), price: value * 0.8))
        l = try XCTUnwrap(e.saleListing(companyID: id))
        XCTAssertEqual(l.round, 3)
        XCTAssertEqual(l.offers.count, 2)
        let cash0 = e.state.cash
        let got = try XCTUnwrap(e.hammerSale(companyID: id))
        XCTAssertGreaterThan(got, 0)
        XCTAssertEqual(e.state.company(id)?.status, .sold)
        XCTAssertGreaterThan(e.state.cash, cash0)
        XCTAssertNil(e.saleListing(companyID: id))
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAuctionWithoutBidsEndsUnsoldAndOnlyWholeCompaniesGoToAuction() throws {
        var (c, idc) = try shop(seed: 23)
        let v = CompanySale.estimatedValue(c.state, companyID: idc, data: c.data)
        XCTAssertEqual(c.startSale(companyID: idc, percent: 100, method: .bidding, reserve: v * 0.3), .started)
        tick(&c, weeks: 8)
        XCTAssertNil(c.saleListing(companyID: idc), "the auction ended with no sale")
        XCTAssertEqual(c.state.company(idc)?.status, .open)
        guard case .refused = c.startSale(companyID: idc, percent: 40, method: .bidding) else { return XCTFail("a part cannot go to auction") }
    }

    func testOneQuoteShowsValueFeeTaxAndWhatYouKeepForEveryMethod() throws {
        let (e, id) = try shop(seed: 24)
        for method in CompanySale.Method.allCases {
            let q = try XCTUnwrap(e.saleQuote(companyID: id, percent: 30, method: method))
            XCTAssertEqual(q.pct, 30)
            XCTAssertEqual(q.stakeValue, q.companyValue * 0.3, accuracy: 1)
            XCTAssertLessThanOrEqual(q.youGet, q.expected + 0.5)
            XCTAssertGreaterThanOrEqual(q.tax, 0)
            if method != .ipo { XCTAssertEqual(q.ownershipAfter, 70, accuracy: 0.5) }
        }
        XCTAssertEqual(try XCTUnwrap(e.saleQuote(companyID: id, percent: 100, method: .offers)).ownershipAfter, 0, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(e.saleQuote(companyID: id, percent: 3, method: .offers)).pct, 10, "the smallest part is ten percent")
    }

    func testSellingAPartListsThatPartAndOnlyOneSaleRunsAtATime() throws {
        var (e, id) = try shop(seed: 25)
        XCTAssertEqual(e.startSale(companyID: id, percent: 40, method: .offers), .started)
        let l = try XCTUnwrap(e.saleListing(companyID: id))
        XCTAssertEqual(l.pct, 40)
        XCTAssertEqual(l.route, "private")
        guard case .refused = e.startSale(companyID: id, percent: 40, method: .bidding) else { return XCTFail("one sale at a time") }
        guard case .refused = e.startSale(companyID: id, percent: 40, method: .ipo) else { return XCTFail("a listed company cannot also go public") }
    }

    func testASmallYoungCompanyCannotGoPublicAndSaysWhy() throws {
        var (e, id) = try shop(seed: 26)
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].foundedWeek = s.week - 2 }
        let q = try XCTUnwrap(e.saleQuote(companyID: id, percent: 30, method: .ipo))
        XCTAssertNotNil(q.problem)
        guard case .refused(let why) = e.startSale(companyID: id, percent: 30, method: .ipo) else { return XCTFail() }
        XCTAssertFalse(why.isEmpty)
        XCTAssertFalse(e.isListed(companyID: id))
    }

    func testAStakeGoesToPlayersAndTheServerSaleBooksBothSides() throws {
        var (e, id) = try shop(seed: 24)
        XCTAssertEqual(e.startSale(companyID: id, percent: 25, method: .offers), .started)
        XCTAssertNotNil(e.playerSaleUntil(companyID: id), "a stake is shown to players")
        let l = try XCTUnwrap(e.companyListing(companyID: id, ownerID: "me", ownerName: "Me", profileCode: "YOU", linkKey: "me", askPrice: 10_000))
        XCTAssertEqual(l.share, 0.25, accuracy: 0.0001)
        XCTAssertEqual(PlayerDeals.listing(fromSnapshot: PlayerDeals.snapshot(l), id: "x", ownerID: "o", ownerName: "O", profileCode: "P", linkKey: "k", isFriend: false,
                                           askPrice: 1, expiresDay: 9, currencyCode: "GBP").share, 0.25, accuracy: 0.0001)
        XCTAssertTrue(e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: "Ann", profileCode: "P1"), price: 5_000))
        let own0 = try XCTUnwrap(e.state.company(id)).ownership
        var fx = 1.0
        e.update { s, _, c in fx = c.currency("UK", s).rate }
        let key = "seed\(e.state.seed).C\(id)"
        let sold = OnlineSettlement(id: "st-1", amount: 5_000 / fx, currency: "GBP", kind: "company_stake_sale", label: "Sold a stake",
                                    meta: .object(["listingKey": .string(key), "buyer": "Ann", "share": 0.25]))
        XCTAssertEqual(e.bookOnlineSettlements([sold]).count, 1)
        XCTAssertLessThan(try XCTUnwrap(e.state.company(id)).ownership, own0)
        XCTAssertEqual(e.state.company(id)?.status, .open)
        XCTAssertNil(e.saleListing(companyID: id))
        let nw0 = e.netWorth.total
        let bought = OnlineSettlement(id: "st-2", amount: -5_200 / fx, currency: "GBP", kind: "company_stake_purchase", label: "Bought a stake",
                                      meta: .object(["offerID": "o-1", "price": .number(5_000 / fx), "name": "Bo's Bakery", "seller": "Bo", "share": 0.2]))
        XCTAssertEqual(e.bookOnlineSettlements([bought, bought]).count, 2)
        XCTAssertEqual(PlayerStakes.all(e.state).map { $0.company }, ["Bo's Bakery"])
        XCTAssertEqual(e.netWorth.total, nw0 - 200, accuracy: 2, "the stake keeps its price in net worth, only the tax is gone")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }
}
