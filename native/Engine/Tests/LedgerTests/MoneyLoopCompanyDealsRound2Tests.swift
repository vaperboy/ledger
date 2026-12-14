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

    private func shownToPlayers(_ e: inout GameEngine, _ id: Int, ask: Double) throws -> PlayerDeals.CompanyListing {
        XCTAssertEqual(e.startSale(companyID: id, percent: 100, method: .offers), .started)
        return try XCTUnwrap(e.companyListing(companyID: id, ownerID: "o1", ownerName: "Olga", profileCode: "PO", linkKey: "key-o", askPrice: ask), "no player listing could be made")
    }

    private func marketReference(_ e: GameEngine, _ id: Int) throws -> Double {
        var probe = e
        guard case .refused(let text) = probe.listBusinessForSale(companyID: id, price: 1), let open = text.lastIndex(of: "("), let close = text.lastIndex(of: ")"),
              let reference = Double(text[text.index(after: open)..<close]) else { throw SetupFailure("the market gave no reference price for the business") }
        return reference
    }

    private func liveCompanies(_ e: GameEngine) -> Int { e.state.companies.filter { $0.status.isLive }.count }

    func testBuyingAPlayerCompanyAtItsAskLeavesNetWorthNoHigher() throws {
        for factor in [0.9, 1.0, 1.2] {
            var (e, id) = try shop()
            let ask = (worth(e, id) * factor / 1000).rounded() * 1000
            let listing = try shownToPlayers(&e, id, ask: ask)
            let a = MoneyLoop.book(e)
            guard case .ok = e.buyPlayerCompany(listing, price: ask, buyerLinkKeys: []) else { XCTFail("purchase at \(MoneyLoop.money(ask)) refused"); continue }
            let b = MoneyLoop.book(e)
            XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "company worth \(MoneyLoop.money(worth(e, id))) bought at \(MoneyLoop.money(ask)): net worth went from \(MoneyLoop.money(a.worth)) to \(MoneyLoop.money(b.worth))")
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        }
    }

    func testBuyingAPlayerCompanyAtTheLowestPriceTheSellerWouldTakeLeavesNetWorthNoHigher() throws {
        var (e, id) = try shop()
        let value = worth(e, id)
        let listing = try shownToPlayers(&e, id, ask: value * 0.5)
        let a = MoneyLoop.book(e)
        let price = (min(listing.askPrice, max(PlayerDeals.value(listing) * PlayerDeals.sellerFloor, listing.askPrice * 0.8)) / 1000).rounded(.up) * 1000
        guard case .ok = e.buyPlayerCompany(listing, price: price, buyerLinkKeys: []) else { return XCTFail("purchase at \(MoneyLoop.money(price)) refused") }
        let b = MoneyLoop.book(e)
        XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "company worth \(MoneyLoop.money(value)) bought at \(MoneyLoop.money(price)): net worth went from \(MoneyLoop.money(a.worth)) to \(MoneyLoop.money(b.worth))")
    }

    func testBuyingAPlayerCompanyAtAnyPriceThatIsNotAPriceCreatesNothing() throws {
        for price in [-1, 0, Double.nan, .infinity, -.infinity, 1e-9] as [Double] {
            var (e, id) = try shop()
            let listing = try shownToPlayers(&e, id, ask: 500_000)
            let a = MoneyLoop.book(e)
            let count = liveCompanies(e)
            let r = e.buyPlayerCompany(listing, price: price, buyerLinkKeys: [])
            let b = MoneyLoop.book(e)
            XCTAssertFalse(b.cash.isNaN || b.worth.isNaN, "price \(price): cash or net worth is not a number")
            XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "price \(price) (\(r)): net worth rose by \(MoneyLoop.money(b.worth - a.worth)), companies \(count) to \(liveCompanies(e))")
            XCTAssertLessThanOrEqual(b.cash, a.cash + MoneyLoop.tolerance, "price \(price) (\(r)): cash rose by \(MoneyLoop.money(b.cash - a.cash))")
        }
    }

    func testBuyingAPlayerCompanyThenSellingItStraightBackNeverRaisesNetWorth() throws {
        var (e, id) = try shop()
        let ask = (worth(e, id) / 1000).rounded() * 1000
        let listing = try shownToPlayers(&e, id, ask: ask)
        let a = MoneyLoop.book(e)
        guard case .ok(let bought) = e.buyPlayerCompany(listing, price: ask, buyerLinkKeys: []) else { return XCTFail("purchase refused") }
        e.update { s, _, _ in
            guard let i = s.companyIndex(bought) else { return }
            s.companies[i].openedWeek = s.week - 200
        }
        guard e.startSale(companyID: bought, percent: 100, method: .offers) == .started else { throw XCTSkip("the new company cannot be sold straight away") }
        let value = worth(e, bought)
        let price = (value / 1000).rounded(.down) * 1000
        guard e.addPlayerSaleOffer(companyID: bought, buyer: CompanySale.PlayerBuyer(name: "Bea", profileCode: "PB"), price: price), let offer = e.saleListing(companyID: bought)?.offers.first else { throw XCTSkip("no offer could be placed on the new company") }
        _ = e.acceptBuyerOffer(companyID: bought, offerID: offer.id)
        let b = MoneyLoop.book(e)
        XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "bought for \(MoneyLoop.money(ask)), sold for \(MoneyLoop.money(price)): net worth went from \(MoneyLoop.money(a.worth)) to \(MoneyLoop.money(b.worth))")
    }

    func testBuyingYourOwnCompanyListingThroughTheLinkKeyCheckIsRefused() throws {
        var (e, id) = try shop()
        let listing = try shownToPlayers(&e, id, ask: 400_000)
        let a = MoneyLoop.book(e)
        let r = e.buyPlayerCompany(listing, price: 400_000, buyerLinkKeys: [listing.linkKey])
        XCTAssertEqual(r, .notAllowed("Not available: linked account"))
        MoneyLoop.noGain("buying a linked account's listing", from: a, to: MoneyLoop.book(e))
    }

    func testPlayerCompanyBuyPlanCostsAtLeastThePrice() throws {
        var (e, id) = try shop()
        let listing = try shownToPlayers(&e, id, ask: 400_000)
        for price in [1.0, 400_000, 1e12] {
            guard let plan = e.playerCompanyBuyPlan(listing, price: price) else { continue }
            XCTAssertGreaterThanOrEqual(plan.cashNeeded, price, "buying at \(price) needs only \(plan.cashNeeded)")
        }
        for price in [-1, 0, Double.nan, .infinity] as [Double] {
            XCTAssertNil(e.playerCompanyBuyPlan(listing, price: price), "a buy plan was made for price \(price)")
        }
    }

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
