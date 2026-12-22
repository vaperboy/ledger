import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class ImportTests: XCTestCase {
    private let timber = GoodID.timber

    func testAnImportCostsTheMarkedUpMarketPriceAndArrivesAfterFiveDays() throws {
        var e = try BuildTestSupport.engine()
        let market = try XCTUnwrap(e.goodsMarketQuote(timber, countryCode: "UK")).price
        let quote = try XCTUnwrap(e.importQuote(timber, quantity: 4))
        XCTAssertEqual(quote.unitPrice, market * 1.25, accuracy: 0.01)
        XCTAssertEqual(quote.days, 5)
        let cash = e.state.cash
        _ = try e.importGoods(timber, quantity: 4).get()
        XCTAssertEqual(cash - e.state.cash, quote.total, accuracy: 0.01)
        XCTAssertEqual(e.state.stockHeld(of: timber), 0)
        for _ in 0..<4 { _ = e.nextDay() }
        XCTAssertEqual(e.state.stockHeld(of: timber), 0)
        for _ in 0..<2 { _ = e.nextDay() }
        XCTAssertEqual(e.state.stockHeld(of: timber), 4)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testImportsGetDearerWithTheirShareOfWhatIsBought() throws {
        var e = try BuildTestSupport.engine()
        let first = try XCTUnwrap(e.importQuote(timber, quantity: 1)).unitPrice
        _ = try e.importGoods(timber, quantity: 50).get()
        let market = try XCTUnwrap(e.goodsMarketQuote(timber, countryCode: "UK")).price
        let second = try XCTUnwrap(e.importQuote(timber, quantity: 1)).unitPrice
        XCTAssertGreaterThan(second, first)
        XCTAssertEqual(second, market * 1.5, accuracy: 0.01)
        XCTAssertEqual(e.goodsMarketQuote(timber, countryCode: "UK")?.supply, GoodsMarket.householdDemand(timber, countryCode: "UK", countries: e.data.countries), "imports are never supply")
    }

    func testImportsAreNotPossibleWithoutCashOrForServices() throws {
        var e = try BuildTestSupport.engine()
        XCTAssertNil(e.importQuote(GoodID(rawValue: "legal"), quantity: 1))
        e.update { s, _, _ in s.cash = 1 }
        XCTAssertThrowsError(try e.importGoods(timber, quantity: 1).get())
    }

    func testShopsDoNotRunDryWhileTheirImportsTakeFiveDays() throws {
        for trade in ["cafe", "bakery"] {
            var e = try ScenarioTests.engine("UK", seed: 3)
            let id = ScenarioTests.start(&e, trade)
            var dry: [Double] = []
            var days = 0
            var openDays = 0
            while openDays < 13 * 7, days < 400 {
                _ = e.nextDay()
                days += 1
                let co = try XCTUnwrap(e.state.company(id))
                guard co.status == .open else { continue }
                openDays += 1
                if openDays > 7, openDays % 7 == 0 { dry.append(GoodsFlow.lastFill(co)) }
            }
            XCTAssertEqual(dry.count, 12, trade)
            XCTAssertGreaterThan(dry.min() ?? 0, 0.8, "\(trade) \(dry)")
        }
    }
}
