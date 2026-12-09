import XCTest
import GameCore
@testable import PlayerMarket

final class PlayerMarketModelTests: XCTestCase {
    private let alice = MarketFixtures.alice
    private let truck = MarketFixtures.truckModel

    private func request(assets: Int = 1, price: Double, age: Int = 0, good: GoodID? = MarketFixtures.truckModel) -> ListingRequest {
        ListingRequest(seller: alice, kind: .equipmentOrVehicle, countryCode: "NO", good: good, assets: (1...assets).map { AssetRef(kind: .vehicle, id: $0) }, unitPrice: price, ageYears: age)
    }

    private func modelTrades(_ prices: [Double], model: GoodID = MarketFixtures.truckModel) -> [TradeRecord] {
        prices.enumerated().map { TradeRecord(countryCode: "NO", subject: .model(model.rawValue), unitPrice: $1, day: $0) }
    }

    func testServerKeysMatchSubjectStrings() {
        XCTAssertEqual(ModelKey.subject(trade: "bakery", equipmentID: "oven").serverKey, "model:eq.bakery.oven")
        XCTAssertEqual(ModelKey.subject(vehicleModelID: "truck").serverKey, "model:veh.truck")
        XCTAssertEqual(ReferenceSubject.good(MarketFixtures.flour).serverKey, "good:flour")
        XCTAssertEqual(ReferenceSubject.kind(.plot).serverKey, "kind:plot")
    }

    func testListingSubjectIsTheModelForEquipmentAndGoodForGoods() throws {
        let (state, id) = MarketFixtures.listed(request(price: 5000), base: 10_000)
        XCTAssertEqual(state.listing(id)?.subject, .model("veh.truck"))
        let (goodsState, goodsID) = MarketFixtures.listed(MarketFixtures.goodsRequest())
        XCTAssertEqual(goodsState.listing(goodsID)?.subject, .good(MarketFixtures.flour))
    }

    func testEquipmentListingNeedsAModel() {
        XCTAssertEqual(ListingActions.list(state: MarketState(), request: request(price: 5000, good: nil), today: 0, basePrice: 10_000), .failure(.invalidListing(.missingGood)))
    }

    func testUsedFormulaAppliesWithFewTrades() {
        XCTAssertEqual(UsedPrice.fromBase(10_000, ageYears: 0), 7800, accuracy: 0.0001)
        XCTAssertEqual(UsedPrice.fromBase(10_000, ageYears: 3), 7800 * 0.86 * 0.86 * 0.86, accuracy: 0.0001)
        XCTAssertEqual(UsedPrice.fromBase(10_000, ageYears: 99), UsedPrice.fromBase(10_000, ageYears: 30), accuracy: 0.0001)
        XCTAssertEqual(UsedPrice.fromBase(10_000, ageYears: -4), 7800, accuracy: 0.0001)
        var state = MarketState()
        state.trades = modelTrades([9000, 9000])
        let reference = state.referencePrice(countryCode: "NO", subject: .model("veh.truck"), basePrice: 10_000, ageYears: 2)
        XCTAssertEqual(reference, 7800 * 0.86 * 0.86, accuracy: 0.0001)
    }

    func testThreeTradesOverrideTheUsedFormula() {
        var state = MarketState()
        state.trades = modelTrades([9000, 9500, 9100])
        XCTAssertEqual(state.referencePrice(countryCode: "NO", subject: .model("veh.truck"), basePrice: 10_000, ageYears: 10), 9100)
    }

    func testModelsHaveSeparateReferences() {
        var state = MarketState()
        state.trades = modelTrades([20_000, 20_000, 20_000], model: MarketFixtures.ovenModel)
        XCTAssertEqual(state.referencePrice(countryCode: "NO", subject: .model("veh.truck"), basePrice: 10_000), 7800, accuracy: 0.0001)
        XCTAssertEqual(state.referencePrice(countryCode: "NO", subject: .model("eq.bakery.oven"), basePrice: 10_000), 20_000)
    }

    func testListingBandUsesAgeOfTheListing() {
        let reference = UsedPrice.fromBase(10_000, ageYears: 5)
        XCTAssertNotNil(try? ListingActions.list(state: MarketState(), request: request(price: reference * 2, age: 5), today: 0, basePrice: 10_000).get())
        XCTAssertEqual(ListingActions.list(state: MarketState(), request: request(price: reference * 2.01, age: 5), today: 0, basePrice: 10_000), .failure(.priceOutsideBand(reference: reference)))
        XCTAssertNotNil(try? ListingActions.list(state: MarketState(), request: request(price: reference * 0.5, age: 5), today: 0, basePrice: 10_000).get())
    }

    func testBandForSeveralAssetsScalesWithCount() {
        let single = UsedPrice.fromBase(10_000, ageYears: 0)
        let low = request(assets: 3, price: single * 3 * 0.49)
        XCTAssertEqual(ListingActions.list(state: MarketState(), request: low, today: 0, basePrice: 10_000), .failure(.priceOutsideBand(reference: single * 3)))
        XCTAssertNotNil(try? ListingActions.list(state: MarketState(), request: request(assets: 3, price: single * 3 * 2), today: 0, basePrice: 10_000).get())
    }

    func testBuyRecordsOneTradePerAssetPrice() throws {
        let (state, id) = MarketFixtures.listed(request(assets: 4, price: 24_000), base: 10_000)
        let outcome = try MarketFixtures.buy(state, id, base: 10_000).get()
        XCTAssertEqual(outcome.state.trades, [TradeRecord(countryCode: "NO", subject: .model("veh.truck"), unitPrice: 6000, day: 1)])
    }

    func testRecordedModelTradesMoveTheNextReference() throws {
        var state = MarketState()
        for index in 0..<3 {
            let (listed, id) = MarketFixtures.listed(ListingRequest(seller: alice, kind: .equipmentOrVehicle, countryCode: "NO", good: truck, assets: [AssetRef(kind: .vehicle, id: 10 + index)], unitPrice: 12_000), in: state, base: 10_000)
            state = try MarketFixtures.buy(listed, id, base: 10_000).get().state
        }
        XCTAssertEqual(state.referencePrice(countryCode: "NO", subject: .model("veh.truck"), basePrice: 10_000), 12_000)
    }

    func testBuyRevalidatesBandWithListingAge() {
        var (state, id) = MarketFixtures.listed(request(price: 7800, age: 0), base: 10_000)
        state.trades = modelTrades([20_000, 20_000, 20_000])
        XCTAssertEqual(MarketFixtures.buy(state, id, base: 10_000).mapError { $0 }, .failure(.priceOutsideBand(reference: 20_000)))
    }
}
