import XCTest
import GameCore
@testable import PlayerMarket

final class PlayerMarketBusinessTests: XCTestCase {
    private let seller = MarketFixtures.alice
    private let buyer = MarketFixtures.bob
    private let landlord = MarketFixtures.carol
    private let shop = AssetRef(kind: .building, id: 1)
    private let ovenA = AssetRef(kind: .equipment, id: 2)
    private let van = AssetRef(kind: .vehicle, id: 3)
    private let baker = AssetRef(kind: .employmentContract, id: 4)
    private let rentedPremises = AssetRef(kind: .building, id: 50)

    private func marketWithLease() -> MarketState {
        var state = MarketState()
        state.leases = [Lease(id: 1, building: rentedPremises, landlord: landlord, tenant: seller, monthlyRent: 3000, termMonths: 24, startDay: 0, nextRentDueDay: 30, missedPayments: 0, noticeGivenBy: nil, endsOnDay: nil)]
        state.nextLeaseID = 2
        return state
    }

    private func bundle(leaseIDs: [Int] = [1], loans: [Int] = [77]) -> BusinessBundle {
        BusinessBundle(buildings: [shop], equipment: [ovenA, van], staffContracts: [baker], leaseIDs: leaseIDs, loanIDs: loans)
    }

    private func listBusiness(_ bundle: BusinessBundle, state: MarketState) -> (MarketState, Int) {
        MarketFixtures.listed(ListingRequest(seller: seller, kind: .wholeBusiness, countryCode: "NO", unitPrice: 200_000, bundle: bundle), in: state, base: 200_000)
    }

    func testBundleMovesBuildingsEquipmentStaffAndLease() throws {
        let (state, id) = listBusiness(bundle(), state: marketWithLease())
        let outcome = try MarketFixtures.buy(state, id, buyer: buyer, base: 200_000).get()
        let transfer = AssetsTransfer(assets: [shop, ovenA, van, baker], from: seller, to: buyer)
        XCTAssertTrue(outcome.effects.contains(.assetsTransferred(transfer)))
        XCTAssertEqual(outcome.state.lease(1)?.tenant, buyer)
        XCTAssertEqual(outcome.state.lease(1)?.landlord, landlord)
        XCTAssertEqual(MarketFixtures.moves(outcome.effects, .purchase), [MoneyMove(from: buyer, to: seller, amount: 200_000, category: .purchase)])
        XCTAssertEqual(MarketFixtures.moves(outcome.effects, .saleFee).first?.amount, 6000)
        XCTAssertTrue(outcome.effects.contains(.notice(MarketNotice(recipient: landlord, kind: .leaseTransferred, listingID: nil, leaseID: 1))))
    }

    func testLandlordHasNoSayEvenWithNoticeOrMissedRent() throws {
        var state = marketWithLease()
        state.leases[0].missedPayments = 1
        state.leases[0].noticeGivenBy = .landlord
        state.leases[0].endsOnDay = 500
        let (listed, id) = listBusiness(bundle(), state: state)
        let outcome = try MarketFixtures.buy(listed, id, buyer: buyer, base: 200_000).get()
        XCTAssertEqual(outcome.state.lease(1)?.tenant, buyer)
    }

    func testLoansStayWithSeller() throws {
        let (state, id) = listBusiness(bundle(loans: [77, 78]), state: marketWithLease())
        let outcome = try MarketFixtures.buy(state, id, buyer: buyer, base: 200_000).get()
        XCTAssertTrue(outcome.effects.contains(.loansRetained(owner: seller, loanIDs: [77, 78])))
        let moved = outcome.effects.flatMap { effect -> [AssetRef] in
            if case .assetsTransferred(let transfer) = effect { return transfer.assets } else { return [] }
        }
        XCTAssertEqual(Set(moved), [shop, ovenA, van, baker])
    }

    func testBundleLeaseMustBeHeldBySeller() {
        var state = marketWithLease()
        state.leases[0].tenant = MarketFixtures.carol
        let request = ListingRequest(seller: seller, kind: .wholeBusiness, countryCode: "NO", unitPrice: 200_000, bundle: bundle())
        XCTAssertEqual(ListingActions.list(state: state, request: request, today: 0, basePrice: 200_000), .failure(.leaseNotHeldBySeller))
    }

    func testBundleAssetsAreLockedAgainstSeparateListing() {
        let (state, _) = listBusiness(bundle(), state: marketWithLease())
        let plain = ListingRequest(seller: seller, kind: .equipmentOrVehicle, countryCode: "NO", good: MarketFixtures.truckModel, assets: [ovenA], unitPrice: 1000)
        XCTAssertEqual(ListingActions.list(state: state, request: plain, today: 0, basePrice: 1000), .failure(.alreadyListed))
    }

    func testBundleNeedsAssetsAndWholeBusinessIsNotShipped() throws {
        let empty = ListingRequest(seller: seller, kind: .wholeBusiness, countryCode: "NO", unitPrice: 10, bundle: BusinessBundle())
        XCTAssertEqual(ListingActions.list(state: MarketState(), request: empty, today: 0, basePrice: 10), .failure(.invalidListing(.wrongAssets)))
        let (state, id) = listBusiness(bundle(), state: marketWithLease())
        let outcome = try MarketFixtures.buy(state, id, buyer: buyer, country: "SE", base: 200_000).get()
        XCTAssertFalse(outcome.effects.contains { if case .deliveryScheduled = $0 { return true } else { return false } })
    }

    func testBundleWithOwnedBuildingKeepsItsTenantAndChangesLandlord() throws {
        var state = marketWithLease()
        state.leases.append(Lease(id: 2, building: shop, landlord: seller, tenant: landlord, monthlyRent: 500, termMonths: 6, startDay: 0, nextRentDueDay: 30, missedPayments: 0, noticeGivenBy: nil, endsOnDay: nil))
        let (listed, id) = listBusiness(bundle(), state: state)
        let outcome = try MarketFixtures.buy(listed, id, buyer: buyer, base: 200_000).get()
        XCTAssertEqual(outcome.state.lease(2)?.landlord, buyer)
        XCTAssertEqual(outcome.state.lease(2)?.tenant, landlord)
    }

    func testFillerListsOnlyGoodsWithoutLiveOffer() {
        let (state, _) = MarketFixtures.listed(MarketFixtures.goodsRequest(country: "NO"))
        let missing = MissingOfferFiller.goodsWithoutOffer(state: state, countryCode: "NO", essentialGoods: [MarketFixtures.flour, MarketFixtures.bread], today: 1)
        XCTAssertEqual(missing, [MarketFixtures.bread])
        let otherCountry = MissingOfferFiller.goodsWithoutOffer(state: state, countryCode: "SE", essentialGoods: [MarketFixtures.flour], today: 1)
        XCTAssertEqual(otherCountry, [MarketFixtures.flour])
    }

    func testExpiredOfferCountsAsMissing() {
        let (state, _) = MarketFixtures.listed(MarketFixtures.goodsRequest(country: "NO"), today: 0)
        XCTAssertEqual(MissingOfferFiller.goodsWithoutOffer(state: state, countryCode: "NO", essentialGoods: [MarketFixtures.flour], today: 28), [MarketFixtures.flour])
    }

    func testFillerCreatesFairPriceListingsAndSkipsUnknownBase() throws {
        let computer = OwnerRef.player("computer-no-1")
        let outcome = MissingOfferFiller.fill(state: MarketState(), countryCode: "NO", essentialGoods: [MarketFixtures.flour, MarketFixtures.bread, GoodID(rawValue: "mystery")], basePrices: [MarketFixtures.flour: 10, MarketFixtures.bread: 4.5], filler: computer, quantity: 500, today: 2)
        XCTAssertEqual(outcome.state.listings.count, 2)
        let flour = try XCTUnwrap(outcome.state.listings.first { $0.good == MarketFixtures.flour })
        XCTAssertEqual(flour.unitPrice, 10)
        XCTAssertEqual(flour.quantity, 500)
        XCTAssertEqual(flour.seller, computer)
        XCTAssertEqual(flour.expiresOnDay, 30)
    }

    func testFillerPriceFollowsMarketMedian() throws {
        var state = MarketState()
        state.trades = (0..<3).map { TradeRecord(countryCode: "NO", subject: .good(MarketFixtures.flour), unitPrice: 14, day: $0) }
        let outcome = MissingOfferFiller.fill(state: state, countryCode: "NO", essentialGoods: [MarketFixtures.flour], basePrices: [MarketFixtures.flour: 10], filler: MarketFixtures.carol, quantity: 10, today: 5)
        XCTAssertEqual(outcome.state.listings.first?.unitPrice, 14)
    }

    func testFillerIsIdempotent() {
        let first = MissingOfferFiller.fill(state: MarketState(), countryCode: "NO", essentialGoods: [MarketFixtures.flour], basePrices: [MarketFixtures.flour: 10], filler: MarketFixtures.carol, quantity: 10, today: 0)
        let second = MissingOfferFiller.fill(state: first.state, countryCode: "NO", essentialGoods: [MarketFixtures.flour], basePrices: [MarketFixtures.flour: 10], filler: MarketFixtures.carol, quantity: 10, today: 1)
        XCTAssertEqual(second.state.listings.count, 1)
    }
}
