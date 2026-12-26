import XCTest
import GameCore
import Businesses
@testable import Simulation

final class SalesNeedTests: XCTestCase {
    func testAPriceChangeTodayDoesNotRewriteTheSalesTheLastSevenDaysNeeded() throws {
        var e = try GameEngine.showcase(wealthy: true)
        let cafe = try XCTUnwrap(e.state.liveCompanies.first { $0.type == "cafe" }?.id)
        let before = try XCTUnwrap(e.salesNeed(companyID: cafe))
        let week = try XCTUnwrap(e.companyWeek(companyID: cafe))
        XCTAssertLessThan(week.left, 0)
        let best = try XCTUnwrap(e.salesItems(companyID: cafe).max { $0.recentRevenue < $1.recentRevenue })
        let cost = try XCTUnwrap(e.itemPage(companyID: cafe, itemID: best.id)).unitCost
        let lowest = max(best.marketPrice * SalesItems.priceFloor, cost * 1.02)
        _ = e.setItemPrice(companyID: cafe, itemID: best.id, price: lowest.rounded(.up))
        XCTAssertLessThan(try XCTUnwrap(e.salesItems(companyID: cafe).first { $0.id == best.id }).price, best.price)
        XCTAssertEqual(e.salesNeed(companyID: cafe), before)
    }

    func testASmallLossNeedsOnlyALittleMoreThanWasSold() throws {
        let e = try GameEngine.showcase(wealthy: true)
        for co in e.state.liveCompanies {
            guard let need = e.salesNeed(companyID: co.id), let week = e.companyWeek(companyID: co.id), week.cameIn > 0, need.sold > 0 else { continue }
            if week.left < 0, -week.left < week.cameIn * 0.01 { XCTAssertLessThan(Double(need.needed), need.sold * 1.1, co.type) }
        }
    }
}
