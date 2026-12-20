import XCTest
import GameCore
import Finance
import PlayerMarket
@testable import Businesses
@testable import Events
@testable import Simulation

final class MarketplaceBusinessShareTests: XCTestCase {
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

    private func weeks(_ e: inout GameEngine, _ n: Int, until: (GameEngine) -> Bool) {
        for _ in 0..<(n * 7) {
            e.nextDay()
            if until(e) { return }
        }
    }

    private func fairSharePrice(_ e: GameEngine, _ id: Int, percent: Int) throws -> Double {
        let band = try XCTUnwrap(e.businessShareBand(companyID: id, percent: percent))
        let worth = e.state.businessShareWorth(companyID: id, percent: percent, data: e.data)
        return min(band.highestPrice, max(band.lowestPrice, worth * 0.8))
    }

    private func youPercent(_ e: GameEngine, _ id: Int) -> Double { CapTable.table(e.state.company(id)!).youPct }

    func testAComputerBuyerBuysAListedShareThePlayerIsPaidAndTheBuyerJoinsTheCapTable() throws {
        var (e, id) = try shop()
        let band = try XCTUnwrap(e.businessShareBand(companyID: id, percent: 25))
        let worth = e.state.businessShareWorth(companyID: id, percent: 25, data: e.data)
        guard band.lowestPrice <= worth * 0.85 else { throw XCTSkip("the market band starts above what the share is worth") }
        for _ in 0..<8 where youPercent(e, id) > 99 {
            let listed = e.listBusinessShare(companyID: id, percent: 25, price: band.lowestPrice)
            XCTAssertNotNil(listed.listingID, "\(listed)")
            weeks(&e, 5) { !$0.isShareListedInMarketplace(companyID: id) }
        }
        XCTAssertFalse(e.isShareListedInMarketplace(companyID: id), "a computer buyer took a share priced below its worth")
        XCTAssertEqual(e.state.company(id)?.status, .open, "the business itself is not sold")
        let payment = try XCTUnwrap(e.state.statement.first { $0.label == "Marketplace sale" })
        XCTAssertEqual(payment.amount, band.lowestPrice, accuracy: 0.01)
        XCTAssertEqual(youPercent(e, id), 75, accuracy: 0.01)
        let holder = try XCTUnwrap(CapTable.table(e.state.company(id)!).holders.first { $0.shares > 0 && $0.name == BusinessShareBuyer.investorName })
        XCTAssertEqual(Double(holder.shares) / Double(CapTable.table(e.state.company(id)!).total) * 100, 25, accuracy: 0.01)
        XCTAssertEqual(e.state.company(id)?.ownership ?? 0, 75, accuracy: 0.01)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testTheSellerReceivesThePriceLessTheMarketplaceFeeThroughTheLedger() throws {
        var (e, id) = try shop()
        let price = try fairSharePrice(e, id, percent: 20)
        let listing = try XCTUnwrap(e.listBusinessShare(companyID: id, percent: 20, price: price).listingID)
        let cash0 = e.state.cash
        let gains0 = e.state.tax.gains
        e.update { s, d, _ in
            var world = s.marketWorld
            world.computerCash[BusinessBids.buyerID] = price
            _ = s.marketBuy(listingID: listing, buyer: BusinessBids.buyer, quantity: nil, buyerCountryCode: "UK", world: &world, catalog: MarketCatalog(state: s, data: d))
            world.computerCash[BusinessBids.buyerID] = nil
            s.marketWorld = world
        }
        XCTAssertEqual(e.state.cash - cash0, price - SaleFee.onSale(of: price), accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(e.state.tax.gains, gains0)
        XCTAssertEqual(youPercent(e, id), 80, accuracy: 0.01)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAShareCannotBeListedForTheWholeOfTheHoldingOrBelowTheSmallest() throws {
        var (e, id) = try shop()
        for percent in [0, 100, 150, -5] {
            guard case .refused = e.listBusinessShare(companyID: id, percent: percent, price: 1000) else { return XCTFail("listed \(percent)%") }
        }
        XCTAssertNil(e.state.liveShareListing(companyID: id))
    }

    func testAShareCannotBeListedWhileTheBusinessIsListedWhole() throws {
        var (e, id) = try shop()
        let reference = try XCTUnwrap(e.businessMarketPrice(companyID: id))
        XCTAssertNotNil(e.listBusinessForSale(companyID: id, price: reference).listingID)
        guard case .refused(let why) = e.listBusinessShare(companyID: id, percent: 25, price: 1000) else { return XCTFail("share listed beside a whole listing") }
        XCTAssertTrue(why.contains("whole"), why)
    }

    func testABusinessCannotBeListedWholeWhileAShareIsListed() throws {
        var (e, id) = try shop()
        let price = try fairSharePrice(e, id, percent: 25)
        let reference = try XCTUnwrap(e.businessMarketPrice(companyID: id))
        XCTAssertNotNil(e.listBusinessShare(companyID: id, percent: 25, price: price).listingID)
        guard case .refused(let why) = e.listBusinessForSale(companyID: id, price: reference) else { return XCTFail("listed whole beside a share listing") }
        XCTAssertTrue(why.contains("share"), why)
    }

    func testOnlyOneShareListingPerBusiness() throws {
        var (e, id) = try shop()
        let price = try fairSharePrice(e, id, percent: 20)
        XCTAssertNotNil(e.listBusinessShare(companyID: id, percent: 20, price: price).listingID)
        guard case .refused = e.listBusinessShare(companyID: id, percent: 10, price: price) else { return XCTFail("two share listings") }
    }

    func testABlockedBusinessCannotListAShare() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].set("block27", s.week + 10) }
        guard case .refused(let why) = e.listBusinessShare(companyID: id, percent: 25, price: 1000) else { return XCTFail("listed while blocked") }
        XCTAssertTrue(why.contains("block"), why)
    }

    func testABusinessWithBoardPartnersCannotListAShare() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].set("jv", .object(["members": .array([.object(["id": .string("p1")])])])) }
        guard case .refused(let why) = e.listBusinessShare(companyID: id, percent: 25, price: 1000) else { return XCTFail("listed with a board") }
        XCTAssertTrue(why.contains("board"), why)
    }

    func testTheSellerMustKeepAtLeastOnePercentOfWhatIsLeft() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            _ = CapTable.sellFromYou(&s, i, shares: CapTable.table(s.companies[i]).total * 80 / 100, to: "Bea", paid: 1)
        }
        XCTAssertEqual(youPercent(e, id), 20, accuracy: 0.01)
        guard case .refused = e.listBusinessShare(companyID: id, percent: 20, price: 1000) else { return XCTFail("sold all that was left") }
        guard case .refused = e.listBusinessShare(companyID: id, percent: 25, price: 1000) else { return XCTFail("sold more than held") }
        let price = try fairSharePrice(e, id, percent: 19)
        XCTAssertNotNil(e.listBusinessShare(companyID: id, percent: 19, price: price).listingID)
    }

    func testAShareListedAboveTheBandIsRefused() throws {
        var (e, id) = try shop()
        let band = try XCTUnwrap(e.businessShareBand(companyID: id, percent: 25))
        guard case .refused = e.listBusinessShare(companyID: id, percent: 25, price: band.highestPrice * 3) else { return XCTFail("listed far above the band") }
    }

    func testAListingThatTheOwnerNoLongerCanHonourIsRemovedInsteadOfSold() throws {
        var (e, id) = try shop()
        let price = try fairSharePrice(e, id, percent: 25)
        let listing = try XCTUnwrap(e.listBusinessShare(companyID: id, percent: 25, price: price).listingID)
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            _ = CapTable.sellFromYou(&s, i, shares: CapTable.table(s.companies[i]).total * 80 / 100, to: "Bea", paid: 1)
        }
        let cash0 = e.state.cash
        var outcome: Result<Void, MarketError>?
        e.update { s, d, _ in
            var world = s.marketWorld
            world.computerCash[BusinessBids.buyerID] = price
            outcome = s.marketBuy(listingID: listing, buyer: BusinessBids.buyer, quantity: nil, buyerCountryCode: "UK", world: &world, catalog: MarketCatalog(state: s, data: d))
            s.marketWorld = world
        }
        if case .success = outcome { XCTFail("sold a share the owner no longer held") }
        XCTAssertEqual(e.state.cash, cash0, accuracy: 0.01)
    }

    func testWithdrawingAShareListingFreesTheBusinessToBeListedWhole() throws {
        var (e, id) = try shop()
        let price = try fairSharePrice(e, id, percent: 25)
        let listing = try XCTUnwrap(e.listBusinessShare(companyID: id, percent: 25, price: price).listingID)
        XCTAssertEqual(e.withdrawMarketListing(listing), .done(listingID: listing))
        XCTAssertFalse(e.isShareListedInMarketplace(companyID: id))
        let reference = try XCTUnwrap(e.businessMarketPrice(companyID: id))
        XCTAssertNotNil(e.listBusinessForSale(companyID: id, price: reference).listingID)
    }

    func testAShareIsWorthTheWholeBusinessScaledByItsPercent() throws {
        let (e, id) = try shop()
        let whole = CompanySale.estimatedValue(e.state, companyID: id, data: e.data)
        XCTAssertEqual(e.state.businessShareWorth(companyID: id, percent: 25, data: e.data), whole / 4, accuracy: 0.01)
        let band25 = try XCTUnwrap(e.businessShareBand(companyID: id, percent: 25))
        let band50 = try XCTUnwrap(e.businessShareBand(companyID: id, percent: 50))
        XCTAssertEqual(band50.referencePrice, band25.referencePrice * 2, accuracy: 0.05)
        XCTAssertFalse(BusinessBids.takes(price: band25.highestPrice * 4, worth: whole / 4, draw: 1))
    }

    func testTheWholeBusinessSaleStillWorksAndTheBuyerIsNotOnACapTable() throws {
        var (e, id) = try shop()
        let value = CompanySale.estimatedValue(e.state, companyID: id, data: e.data)
        let reference = try XCTUnwrap(e.businessMarketPrice(companyID: id))
        let price = min(reference * 2, value * 0.5)
        guard price >= reference * 0.5 else { throw XCTSkip("the market band does not reach half of the company's value") }
        XCTAssertNotNil(e.listBusinessForSale(companyID: id, price: price).listingID)
        weeks(&e, 30) { $0.state.company(id)?.status == .sold }
        XCTAssertEqual(e.state.company(id)?.status, .sold)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAShareListingSurvivesASaveAndLoad() throws {
        var (e, id) = try shop()
        let price = try fairSharePrice(e, id, percent: 25)
        XCTAssertNotNil(e.listBusinessShare(companyID: id, percent: 25, price: price).listingID)
        let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertNotNil(back.liveShareListing(companyID: id))
    }
}
