import XCTest
import GameCore
@testable import PlayerMarket

enum MarketFixtures {
    static let alice = OwnerRef.player("alice")
    static let bob = OwnerRef.player("bob")
    static let carol = OwnerRef.player("carol")
    static let flour = GoodID(rawValue: "flour")
    static let bread = GoodID(rawValue: "bread")
    static let flourBase = 10.0
    static let truckModel = GoodID(rawValue: ModelKey.vehicle(modelID: "truck"))
    static let ovenModel = GoodID(rawValue: ModelKey.equipment(trade: "bakery", equipmentID: "oven"))
    static let regions = RegionTable(regionByCountry: ["NO": "Europe", "SE": "Europe", "AE": "Middle East", "US": "Americas", "CA": "Americas", "JP": "Asia and Pacific"])

    static func goodsRequest(seller: OwnerRef = alice, country: String = "NO", quantity: Int = 100, price: Double = 10) -> ListingRequest {
        ListingRequest(seller: seller, kind: .goods, countryCode: country, good: flour, quantity: quantity, unitPrice: price)
    }

    static func listed(_ request: ListingRequest, in state: MarketState = MarketState(), today: Int = 0, base: Double = flourBase) -> (MarketState, Int) {
        guard case .success(let outcome) = ListingActions.list(state: state, request: request, today: today, basePrice: base), let id = outcome.listingID else {
            XCTFail("listing failed")
            return (state, 0)
        }
        return (outcome.state, id)
    }

    static func buy(_ state: MarketState, _ id: Int, buyer: OwnerRef = bob, quantity: Int? = nil, funds: Double = 10_000_000, today: Int = 1, country: String = "NO", logistics: BuyerLogistics = BuyerLogistics(), base: Double = flourBase) -> Result<MarketOutcome, MarketError> {
        BuyAction.buy(state: state, request: BuyRequest(listingID: id, buyer: buyer, quantity: quantity, buyerFunds: funds, today: today, buyerCountryCode: country, regions: regions, logistics: logistics, basePrice: base))
    }

    static func moves(_ effects: [MarketEffect], _ category: MoneyCategory) -> [MoneyMove] {
        effects.compactMap { if case .money(let move) = $0, move.category == category { return move } else { return nil } }
    }
}

final class PlayerMarketPricingTests: XCTestCase {
    func testBandAcceptsHalfToDoubleAndRejectsOutside() {
        XCTAssertTrue(PriceBand.contains(5, reference: 10))
        XCTAssertTrue(PriceBand.contains(20, reference: 10))
        XCTAssertFalse(PriceBand.contains(4.99, reference: 10))
        XCTAssertFalse(PriceBand.contains(20.01, reference: 10))
    }

    func testListingOutsideBandIsRejectedForEveryKind() {
        let low = MarketFixtures.goodsRequest(price: 4)
        XCTAssertEqual(ListingActions.list(state: MarketState(), request: low, today: 0, basePrice: 10), .failure(.priceOutsideBand(reference: 10)))
        let plot = ListingRequest(seller: MarketFixtures.alice, kind: .plot, countryCode: "NO", assets: [AssetRef(kind: .plot, id: 1)], unitPrice: 250_000)
        XCTAssertEqual(ListingActions.list(state: MarketState(), request: plot, today: 0, basePrice: 100_000), .failure(.priceOutsideBand(reference: 100_000)))
    }

    func testReferenceFallsBackToBaseWithFewTrades() {
        let trades = [TradeRecord(countryCode: "NO", subject: .good(MarketFixtures.flour), unitPrice: 30, day: 1)]
        XCTAssertEqual(ReferencePrice.resolve(trades: trades, countryCode: "NO", subject: .good(MarketFixtures.flour), basePrice: 10), 10)
    }

    func testReferenceIsMedianOfRecentTradesInThatCountryOnly() {
        var trades = [12.0, 14.0, 13.0, 100.0].map { TradeRecord(countryCode: "NO", subject: .good(MarketFixtures.flour), unitPrice: $0, day: 1) }
        trades.append(TradeRecord(countryCode: "SE", subject: .good(MarketFixtures.flour), unitPrice: 1, day: 1))
        XCTAssertEqual(ReferencePrice.resolve(trades: trades, countryCode: "NO", subject: .good(MarketFixtures.flour), basePrice: 10), 13.5)
        XCTAssertEqual(ReferencePrice.resolve(trades: trades, countryCode: "DE", subject: .good(MarketFixtures.flour), basePrice: 10), 10)
    }

    func testReferenceUsesOnlyTheLatestWindow() {
        let old = (0..<ReferencePrice.window).map { TradeRecord(countryCode: "NO", subject: .good(MarketFixtures.flour), unitPrice: 5, day: $0) }
        let recent = (0..<ReferencePrice.window).map { TradeRecord(countryCode: "NO", subject: .good(MarketFixtures.flour), unitPrice: 15, day: 100 + $0) }
        XCTAssertEqual(ReferencePrice.resolve(trades: old + recent, countryCode: "NO", subject: .good(MarketFixtures.flour), basePrice: 10), 15)
    }

    func testTradesMoveTheBandForLaterListings() {
        var state = MarketState()
        state.trades = (0..<3).map { TradeRecord(countryCode: "NO", subject: .good(MarketFixtures.flour), unitPrice: 30, day: $0) }
        XCTAssertEqual(ListingActions.list(state: state, request: MarketFixtures.goodsRequest(price: 10), today: 5, basePrice: 10), .failure(.priceOutsideBand(reference: 30)))
        XCTAssertNotNil(try? ListingActions.list(state: state, request: MarketFixtures.goodsRequest(price: 40), today: 5, basePrice: 10).get())
    }

    func testTradeHistoryIsBoundedPerSubject() {
        var state = MarketState()
        for day in 0..<(MarketState.tradesKeptPerSubject + 10) {
            state = state.recording(TradeRecord(countryCode: "NO", subject: .good(MarketFixtures.flour), unitPrice: 10, day: day))
        }
        state = state.recording(TradeRecord(countryCode: "SE", subject: .good(MarketFixtures.flour), unitPrice: 10, day: 0))
        XCTAssertEqual(state.trades.count, MarketState.tradesKeptPerSubject + 1)
    }

    func testFeeIsThreePercentPaidBySeller() throws {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest(quantity: 10, price: 12))
        let outcome = try MarketFixtures.buy(state, id).get()
        let fee = try XCTUnwrap(MarketFixtures.moves(outcome.effects, .saleFee).first)
        XCTAssertEqual(fee.amount, 3.6, accuracy: 0.0001)
        XCTAssertEqual(fee.from, MarketFixtures.alice)
        XCTAssertNil(fee.to)
        XCTAssertEqual(SaleFee.onSale(of: 1000), 30)
    }

    func testListingLastsFourWeeksAndExpires() throws {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest(), today: 10)
        XCTAssertEqual(state.listing(id)?.expiresOnDay, 38)
        XCTAssertEqual(ListingActions.expire(state: state, today: 37).state.listings.count, 1)
        let expired = ListingActions.expire(state: state, today: 38)
        XCTAssertTrue(expired.state.listings.isEmpty)
        XCTAssertEqual(expired.effects, [.notice(MarketNotice(recipient: MarketFixtures.alice, kind: .listingExpired, listingID: id, leaseID: nil))])
        XCTAssertEqual(MarketFixtures.buy(state, id, today: 38).mapError { $0 }, .failure(.listingExpired))
    }

    func testRenewIsFreeAndOnlyForSeller() throws {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest(), today: 0)
        let renewed = try ListingActions.renew(state: state, listingID: id, by: MarketFixtures.alice, today: 20).get()
        XCTAssertEqual(renewed.state.listing(id)?.expiresOnDay, 48)
        XCTAssertTrue(renewed.effects.isEmpty)
        XCTAssertEqual(ListingActions.renew(state: state, listingID: id, by: MarketFixtures.bob, today: 20), .failure(.notTheSeller))
        XCTAssertEqual(ListingActions.renew(state: state, listingID: id, by: MarketFixtures.alice, today: 28), .failure(.listingExpired))
    }

    func testWithdrawAnyTimeBySellerOnly() throws {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest())
        XCTAssertEqual(ListingActions.withdraw(state: state, listingID: id, by: MarketFixtures.bob), .failure(.notTheSeller))
        let withdrawn = try ListingActions.withdraw(state: state, listingID: id, by: MarketFixtures.alice).get()
        XCTAssertTrue(withdrawn.state.listings.isEmpty)
    }

    func testEveryKindCanBeListed() {
        let building = AssetRef(kind: .building, id: 1)
        let requests: [ListingRequest] = [
            MarketFixtures.goodsRequest(),
            ListingRequest(seller: MarketFixtures.alice, kind: .equipmentOrVehicle, countryCode: "NO", good: MarketFixtures.truckModel, assets: [AssetRef(kind: .vehicle, id: 2)], unitPrice: 5000),
            ListingRequest(seller: MarketFixtures.alice, kind: .buildingForSale, countryCode: "NO", assets: [building], unitPrice: 500_000),
            ListingRequest(seller: MarketFixtures.alice, kind: .buildingForRent, countryCode: "NO", assets: [AssetRef(kind: .building, id: 3)], unitPrice: 2000, leaseTermMonths: 12),
            ListingRequest(seller: MarketFixtures.alice, kind: .plot, countryCode: "NO", assets: [AssetRef(kind: .plot, id: 4)], unitPrice: 90_000),
            ListingRequest(seller: MarketFixtures.alice, kind: .wholeBusiness, countryCode: "NO", unitPrice: 300_000, bundle: BusinessBundle(buildings: [AssetRef(kind: .building, id: 5)])),
            ListingRequest(seller: MarketFixtures.alice, kind: .businessShare, countryCode: "NO", unitPrice: 80_000, bundle: .share(companyID: 1, percent: 25)),
            ListingRequest(seller: MarketFixtures.alice, kind: .plotForRent, countryCode: "NO", assets: [AssetRef(kind: .plot, id: 6)], unitPrice: 900, leaseTermMonths: 1)
        ]
        var state = MarketState()
        for request in requests {
            let base = request.kind == .goods ? 10 : request.unitPrice
            guard case .success(let outcome) = ListingActions.list(state: state, request: request, today: 0, basePrice: base) else { return XCTFail("\(request.kind)") }
            state = outcome.state
        }
        XCTAssertEqual(state.listings.map(\.kind), ListingKind.allCases)
    }

    func testInvalidListingsAreRejected() {
        let wrong = ListingRequest(seller: MarketFixtures.alice, kind: .plot, countryCode: "NO", assets: [AssetRef(kind: .building, id: 1)], unitPrice: 10)
        XCTAssertEqual(ListingActions.list(state: MarketState(), request: wrong, today: 0, basePrice: 10), .failure(.invalidListing(.wrongAssets)))
        let noGood = ListingRequest(seller: MarketFixtures.alice, kind: .goods, countryCode: "NO", unitPrice: 10)
        XCTAssertEqual(ListingActions.list(state: MarketState(), request: noGood, today: 0, basePrice: 10), .failure(.invalidListing(.missingGood)))
        let noTerm = ListingRequest(seller: MarketFixtures.alice, kind: .buildingForRent, countryCode: "NO", assets: [AssetRef(kind: .building, id: 1)], unitPrice: 10)
        XCTAssertEqual(ListingActions.list(state: MarketState(), request: noTerm, today: 0, basePrice: 10), .failure(.invalidListing(.missingLeaseTerm)))
    }

    func testAssetCannotBeListedTwice() {
        let request = ListingRequest(seller: MarketFixtures.alice, kind: .plot, countryCode: "NO", assets: [AssetRef(kind: .plot, id: 4)], unitPrice: 90_000)
        let (state, _) = MarketFixtures.listed(request, base: 90_000)
        XCTAssertEqual(ListingActions.list(state: state, request: request, today: 0, basePrice: 90_000), .failure(.alreadyListed))
    }
}
