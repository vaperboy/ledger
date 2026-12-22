import XCTest
import GameCore
import Finance
import Production
@testable import Businesses
import PlayerMarket
@testable import Simulation

final class GoodsMarketTests: XCTestCase {
    private let timber = GoodID.timber

    private func days(_ e: inout GameEngine, _ count: Int, _ each: (inout GameState) -> Void) {
        for _ in 0..<count {
            e.update { s, data, _ in
                each(&s)
                GoodsMarket.step(&s, countries: data.countries)
            }
        }
    }

    private func price(_ e: GameEngine) throws -> Double {
        try XCTUnwrap(e.goodsMarketQuote(timber, countryCode: "UK")).price
    }

    func testTheClassTableMatchesTheMarketRules() {
        let rules = GoodsMarketRules.bundled
        XCTAssertEqual(rules.classes["raw"], .init(low: 0.5, high: 2.5, sensitivity: 0.6, dailyLimit: 0.04))
        XCTAssertEqual(rules.classes["processed"], .init(low: 0.6, high: 2.0, sensitivity: 0.5, dailyLimit: 0.03))
        XCTAssertEqual(rules.classes["finished"], .init(low: 0.75, high: 1.4, sensitivity: 0.35, dailyLimit: 0.02))
        XCTAssertEqual(GoodsMarket.priceClass(of: GoodID(rawValue: "logs")), rules.classes["raw"])
        XCTAssertEqual(GoodsMarket.priceClass(of: timber), rules.classes["processed"])
        XCTAssertEqual(GoodsMarket.priceClass(of: GoodID(rawValue: "bread")), rules.classes["finished"])
        XCTAssertNil(GoodsMarket.priceClass(of: GoodID(rawValue: "power")))
        XCTAssertEqual(rules.importMarkupLow, 1.25)
        XCTAssertEqual(rules.importMarkupHigh, 1.5)
        XCTAssertEqual(rules.deliveryDays, 5)
    }

    func testZeroSupplyIsTheTopAndZeroDemandTheBottomOfTheRange() {
        let rules = GoodsMarketRules.bundled
        let raw = rules.classes["raw"]!
        XCTAssertEqual(rules.target(demand: 10, supply: 0, priceClass: raw), 2.5)
        XCTAssertEqual(rules.target(demand: 0, supply: 10, priceClass: raw), 0.5)
    }

    func testPriceRisesWithDemandWithinTheDailyLimitAndTheRange() throws {
        var e = try BuildTestSupport.engine()
        let start = try price(e)
        var last = start
        for _ in 0..<60 {
            days(&e, 1) { GoodsMarket.wanted(&$0, self.timber, "UK", units: 100_000) }
            let now = try price(e)
            XCTAssertGreaterThanOrEqual(now, last - 0.001)
            XCTAssertLessThanOrEqual(now, last * 1.03 + 0.001)
            last = now
        }
        XCTAssertEqual(last, start * 2, accuracy: start * 0.01)
    }

    func testPriceFallsWhenTheMarketIsDumpedAndRecoversAfterwards() throws {
        var e = try BuildTestSupport.engine()
        let start = try price(e)
        days(&e, 60) { GoodsMarket.offered(&$0, self.timber, "UK", units: 100_000) }
        XCTAssertEqual(try price(e), start * 0.6, accuracy: start * 0.01)
        days(&e, 200) { _ in }
        XCTAssertEqual(try price(e), start, accuracy: start * 0.01)
    }

    func testAServerQuoteOverridesTheLocalPrice() throws {
        var e = try BuildTestSupport.engine()
        e.applyGoodsMarketQuotes([GoodsMarketQuote(good: timber, countryCode: "UK", price: 12_345, demand: 8, supply: 2)])
        days(&e, 10) { GoodsMarket.offered(&$0, self.timber, "UK", units: 100_000) }
        XCTAssertEqual(try price(e), 12_345)
        XCTAssertEqual(e.goodsMarketQuote(timber, countryCode: "UK")?.demand, 8)
        XCTAssertEqual(BuildTestSupport.rules(e).property.materialPrice(timber), 12_345)
        e.applyGoodsMarketQuotes([])
        XCTAssertNotEqual(try price(e), 12_345)
    }

    func testTheReferencePriceOfGoodsIsTheMarketPriceNotPastTrades() {
        let trades = (0..<5).map { TradeRecord(countryCode: "UK", subject: .good(self.timber), unitPrice: 1, day: $0) }
        XCTAssertEqual(ReferencePrice.resolve(trades: trades, countryCode: "UK", subject: .good(timber), basePrice: 100), 100)
    }

    func testBuyingOnTheMarketCountsAsDemandAndRaisesTheMaterialsIndex() throws {
        var e = try BuildTestSupport.engine()
        days(&e, 40) { s in for good in GoodID.buildingMaterials { GoodsMarket.wanted(&s, good, "UK", units: 100_000) } }
        XCTAssertGreaterThan(CommodityMarket.constructionGoodsIndex(e.state), 1.5)
    }
}
