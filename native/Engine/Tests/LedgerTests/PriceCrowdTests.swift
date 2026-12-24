import XCTest
import GameCore
import Countries
@testable import Businesses
@testable import Simulation

final class PriceCrowdTests: XCTestCase {
    func testTwentyPeopleFollowTheDemandFigures() {
        let crowd = PriceCrowd(unitsAtCheapest: 100, units: 50, unitsIfDearer: 30)
        XCTAssertEqual(crowd.buy, 6)
        XCTAssertEqual(crowd.hesitate, 4)
        XCTAssertEqual(crowd.walk, 10)
        XCTAssertEqual(PriceCrowd(unitsAtCheapest: 0, units: 0, unitsIfDearer: 0).walk, 20)
    }

    func testTheWholeMenuMovesToATierInsideTheAllowedRange() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 14)
        let range = e.itemPriceRange(companyID: id)
        for tier in PriceTier.allCases {
            let menu = e.menuPrices(companyID: id, tier: tier)
            XCTAssertFalse(menu.isEmpty)
            let refused = e.setMenuPrices(companyID: id, prices: Dictionary(uniqueKeysWithValues: menu.map { ($0.id, $0.price) }))
            XCTAssertTrue(refused.isEmpty, refused.joined(separator: ", "))
            for item in e.salesItems(companyID: id) {
                XCTAssertGreaterThanOrEqual(item.price, item.marketPrice * range.lowerBound - 0.01)
                XCTAssertLessThanOrEqual(item.price, item.marketPrice * range.upperBound + 0.01)
            }
        }
    }

    func testThePartsOfAPriceAddUp() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 21)
        let item = try XCTUnwrap(e.salesItems(companyID: id).first)
        let cost = try XCTUnwrap(e.itemPage(companyID: id, itemID: item.id)).unitCost
        let p = e.priceParts(companyID: id, price: item.price, unitCost: cost)
        XCTAssertTrue(p.hasWeek)
        XCTAssertEqual(p.materials + p.staff + p.rent + p.running + p.tax + p.keep, item.price, accuracy: 0.001)
    }

    func testFeelingFollowsTheMarketPrice() {
        XCTAssertEqual(PriceTier.feeling(price: 80, market: 100), .cheap)
        XCTAssertEqual(PriceTier.feeling(price: 100, market: 100), .fair)
        XCTAssertEqual(PriceTier.feeling(price: 120, market: 100), .premium)
    }
}
