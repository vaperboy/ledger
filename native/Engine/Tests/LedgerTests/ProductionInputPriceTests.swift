import XCTest
import GameCore
import Countries
import Businesses
import Production
@testable import Simulation

final class ProductionInputPriceTests: XCTestCase {
    func testInputsBoughtForALineCostWhatTheyCostInThatCountry() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let good = try XCTUnwrap(ProductionCatalogue.bundled().recipes.first(where: { !$0.inputs.isEmpty })?.inputs.first?.good)
        let base = try XCTUnwrap(ProductionCatalogue.bundled().good(good)?.basePrice)
        let home = try XCTUnwrap(e.data.countries[e.state.homeCountryCode])
        let abroad = try XCTUnwrap(e.data.countries.countries.filter { $0.code != home.code }.max { abs($0.costIndex - home.costIndex) < abs($1.costIndex - home.costIndex) })
        XCTAssertGreaterThan(abs(abroad.costIndex - home.costIndex), 0.05)
        var s = e.state
        BuildRules(state: s, data: e.data).buyInput(&s, good: good, quantity: 10, into: setup.farm, countryCode: abroad.code, business: setup.company)
        let lot = try XCTUnwrap(s.holdings.records.first { $0.detail[MarketStockDetail.country]?.string == abroad.code && $0.detail[MarketStockDetail.good]?.string == good.rawValue })
        let list = base * abroad.costIndex * s.economy.inflationIndex
        let expected = GoodsMarket.importPrice(e.state, good, countryCode: abroad.code, listPrice: list) * DeliveryRules.importFactor(e.state, countryCode: abroad.code)
        XCTAssertEqual(try XCTUnwrap(lot.detail[MarketStockDetail.unitCost]?.double), expected, accuracy: expected * 0.001)
    }
}
