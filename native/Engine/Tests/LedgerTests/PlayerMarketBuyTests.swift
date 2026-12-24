import XCTest
import GameCore
import Countries
@testable import PlayerMarket

final class PlayerMarketBuyTests: XCTestCase {
    private let alice = MarketFixtures.alice
    private let bob = MarketFixtures.bob

    func testBuyAllGoodsMovesMoneyAndGoodsAndRemovesListing() throws {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest(quantity: 10, price: 12))
        let outcome = try MarketFixtures.buy(state, id).get()
        XCTAssertTrue(outcome.state.listings.isEmpty)
        XCTAssertEqual(MarketFixtures.moves(outcome.effects, .purchase), [MoneyMove(from: bob, to: alice, amount: 120, category: .purchase)])
        XCTAssertTrue(outcome.effects.contains(.goodsTransferred(GoodsTransfer(good: MarketFixtures.flour, quantity: 10, countryCode: "NO", from: alice, to: bob))))
        XCTAssertEqual(outcome.state.trades.count, 1)
    }

    func testPartialBuySplitsQuantity() throws {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest(quantity: 100, price: 10))
        let outcome = try MarketFixtures.buy(state, id, quantity: 30).get()
        XCTAssertEqual(outcome.state.listing(id)?.quantity, 70)
        XCTAssertEqual(MarketFixtures.moves(outcome.effects, .purchase).first?.amount, 300)
        let second = try MarketFixtures.buy(outcome.state, id, buyer: MarketFixtures.carol, quantity: 70).get()
        XCTAssertTrue(second.state.listings.isEmpty)
    }

    func testQuantityValidation() {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest(quantity: 5))
        XCTAssertEqual(MarketFixtures.buy(state, id, quantity: 6).mapError { $0 }, .failure(.quantityUnavailable))
        XCTAssertEqual(MarketFixtures.buy(state, id, quantity: 0).mapError { $0 }, .failure(.quantityUnavailable))
        let vehicle = ListingRequest(seller: alice, kind: .equipmentOrVehicle, countryCode: "NO", good: MarketFixtures.truckModel, assets: [AssetRef(kind: .vehicle, id: 1), AssetRef(kind: .vehicle, id: 2)], unitPrice: 5000)
        let (vehicleState, vehicleID) = MarketFixtures.listed(vehicle, base: 5000)
        XCTAssertEqual(MarketFixtures.buy(vehicleState, vehicleID, quantity: 2, base: 5000).mapError { $0 }, .failure(.quantityUnavailable))
    }

    func testInsufficientFundsCountsShippingToo() {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest(country: "SE", quantity: 10, price: 10))
        XCTAssertEqual(MarketFixtures.buy(state, id, funds: 100).mapError { $0 }, .failure(.insufficientFunds(needed: 110)))
        XCTAssertNotNil(try? MarketFixtures.buy(state, id, funds: 110).get())
    }

    func testSellerCannotBuyOwnListingAndMissingListing() {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest())
        XCTAssertEqual(MarketFixtures.buy(state, id, buyer: alice).mapError { $0 }, .failure(.buyerIsSeller))
        XCTAssertEqual(MarketFixtures.buy(state, 99).mapError { $0 }, .failure(.listingNotFound))
    }

    func testBuyRevalidatesBandAgainstCurrentReference() {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest(price: 10))
        var moved = state
        moved.trades = (0..<3).map { TradeRecord(countryCode: "NO", subject: .good(MarketFixtures.flour), unitPrice: 30, day: $0) }
        XCTAssertEqual(MarketFixtures.buy(moved, id).mapError { $0 }, .failure(.priceOutsideBand(reference: 30)))
    }

    func testSameCountryDeliversNextDayWithoutShipping() throws {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest())
        let outcome = try MarketFixtures.buy(state, id, today: 5).get()
        let delivery = try XCTUnwrap(deliveries(outcome).first)
        XCTAssertEqual(delivery.arrivesOnDay, 6)
        XCTAssertEqual(delivery.shippingCost, 0)
        XCTAssertTrue(MarketFixtures.moves(outcome.effects, .shipping).isEmpty)
    }

    func testAbroadDeliveryDaysByDistanceGroup() throws {
        for (country, days) in [("SE", 3), ("AE", 4), ("JP", 5)] {
            let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest(country: country, quantity: 10))
            let outcome = try MarketFixtures.buy(state, id, today: 10).get()
            XCTAssertEqual(deliveries(outcome).first?.arrivesOnDay, 10 + days)
        }
    }

    func testAbroadShippingCostScalesWithDistanceAndQuantity() throws {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest(country: "SE", quantity: 100))
        let (farState, farID) = MarketFixtures.listed(MarketFixtures.goodsRequest(country: "JP", quantity: 100))
        let near = try MarketFixtures.buy(state, id, quantity: 100).get()
        let far = try MarketFixtures.buy(farState, farID, quantity: 100).get()
        XCTAssertEqual(MarketFixtures.moves(near.effects, .shipping).first?.amount, 100)
        XCTAssertEqual(MarketFixtures.moves(far.effects, .shipping).first?.amount, 200)
        XCTAssertEqual(MarketFixtures.moves(far.effects, .shipping).first?.from, bob)
    }

    func testLogisticsPresenceCutsCostAndOneDay() throws {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest(country: "AE", quantity: 100))
        for logistics in [BuyerLogistics(ownsTrucksInDestination: true), BuyerLogistics(ownsWarehouseInDestination: true)] {
            let outcome = try MarketFixtures.buy(state, id, today: 10, logistics: logistics).get()
            XCTAssertEqual(MarketFixtures.moves(outcome.effects, .shipping).first?.amount, 105)
            XCTAssertEqual(deliveries(outcome).first?.arrivesOnDay, 13)
        }
    }

    func testLogisticsDoesNotSlowDomesticBelowOneDay() throws {
        let (state, id) = MarketFixtures.listed(MarketFixtures.goodsRequest())
        let outcome = try MarketFixtures.buy(state, id, today: 5, logistics: BuyerLogistics(ownsTrucksInDestination: true)).get()
        XCTAssertEqual(deliveries(outcome).first?.arrivesOnDay, 6)
    }

    func testEquipmentAbroadShipsPerAsset() throws {
        let request = ListingRequest(seller: alice, kind: .equipmentOrVehicle, countryCode: "SE", good: MarketFixtures.truckModel, assets: [AssetRef(kind: .equipment, id: 1), AssetRef(kind: .vehicle, id: 2)], unitPrice: 8000)
        let (state, id) = MarketFixtures.listed(request, base: 8000)
        let outcome = try MarketFixtures.buy(state, id, today: 0, base: 8000).get()
        XCTAssertEqual(MarketFixtures.moves(outcome.effects, .shipping).first?.amount, 400)
        XCTAssertTrue(outcome.effects.contains(.assetsTransferred(AssetsTransfer(assets: request.assets, from: alice, to: bob))))
    }

    func testBuildingsAndPlotsNeverMoveEvenAbroad() throws {
        let building = ListingRequest(seller: alice, kind: .buildingForSale, countryCode: "SE", assets: [AssetRef(kind: .building, id: 1)], unitPrice: 500_000)
        let plot = ListingRequest(seller: alice, kind: .plot, countryCode: "SE", assets: [AssetRef(kind: .plot, id: 2)], unitPrice: 90_000)
        for (request, base) in [(building, 500_000.0), (plot, 90_000.0)] {
            let (state, id) = MarketFixtures.listed(request, base: base)
            let outcome = try MarketFixtures.buy(state, id, country: "NO", base: base).get()
            XCTAssertTrue(deliveries(outcome).isEmpty)
            XCTAssertTrue(MarketFixtures.moves(outcome.effects, .shipping).isEmpty)
            XCTAssertTrue(outcome.effects.contains(.assetsTransferred(AssetsTransfer(assets: request.assets, from: alice, to: bob))))
        }
    }

    func testSellingLeasedBuildingMovesLandlordRole() throws {
        let building = AssetRef(kind: .building, id: 1)
        var state = MarketState()
        state.leases = [Lease(id: 1, building: building, landlord: alice, tenant: MarketFixtures.carol, monthlyRent: 1000, termMonths: 12, startDay: 0, nextRentDueDay: 30, missedPayments: 0, noticeGivenBy: nil, endsOnDay: nil)]
        let (listed, id) = MarketFixtures.listed(ListingRequest(seller: alice, kind: .buildingForSale, countryCode: "NO", assets: [building], unitPrice: 500_000), in: state, base: 500_000)
        let outcome = try MarketFixtures.buy(listed, id, base: 500_000).get()
        XCTAssertEqual(outcome.state.lease(1)?.landlord, bob)
        XCTAssertEqual(outcome.state.lease(1)?.tenant, MarketFixtures.carol)
    }

    private func deliveries(_ outcome: MarketOutcome) -> [Delivery] {
        outcome.effects.compactMap { if case .deliveryScheduled(let delivery) = $0 { return delivery } else { return nil } }
    }
}

final class PlayerMarketRegionTests: XCTestCase {
    private let table = MarketFixtures.regions

    func testGroupsFollowRegions() {
        XCTAssertEqual(table.distance(from: "NO", to: "SE"), .near)
        XCTAssertEqual(table.distance(from: "US", to: "CA"), .near)
        XCTAssertEqual(table.distance(from: "NO", to: "AE"), .regional)
        XCTAssertEqual(table.distance(from: "AE", to: "NO"), .regional)
        XCTAssertEqual(table.distance(from: "US", to: "JP"), .regional)
        XCTAssertEqual(table.distance(from: "NO", to: "US"), .far)
        XCTAssertEqual(table.distance(from: "NO", to: "JP"), .far)
        XCTAssertEqual(table.distance(from: "AE", to: "JP"), .far)
        XCTAssertEqual(table.distance(from: "AE", to: "US"), .far)
        XCTAssertEqual(table.distance(from: "NO", to: "XX"), .far)
    }

    func testBundledCountriesProduceAllGroups() throws {
        let book = try CountryBook.bundled()
        let bundled = RegionTable(book: book)
        XCTAssertEqual(bundled.regionByCountry.count, book.countries.count)
        let groups = Set(book.countries.flatMap { a in book.countries.map { bundled.distance(from: a.code, to: $0.code) } })
        XCTAssertEqual(groups, Set(DistanceGroup.allCases))
    }
}
