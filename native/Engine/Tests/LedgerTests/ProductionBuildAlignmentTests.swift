import XCTest
import Property
@testable import Production

final class ProductionBuildAlignmentTests: XCTestCase {
    func testConstructionMaterialPricesComeFromTheGoodsList() throws {
        let goods = try ProductionCatalogue.bundled().constructionGoods
        let prices = PropertyTuning.bundled.materialPrices
        XCTAssertEqual(Set(prices.keys), Set(goods.map(\.id.rawValue)))
        for good in goods {
            XCTAssertEqual(prices[good.id.rawValue], good.basePrice, good.id.rawValue)
            XCTAssertEqual(good.unit, .buildUnit, good.id.rawValue)
        }
    }
}
