import XCTest
import GameCore
import Businesses
@testable import Simulation

final class ShowcaseSuppliesTests: XCTestCase {
    func testTheCafeRunsOutWithoutAManagerAndHasPlayerSellers() throws {
        var e = try GameEngine.showcase(days: 30)
        e.seedShowcaseSupplies()
        let cafe = try XCTUnwrap(e.state.companies.first { $0.type == "cafe" })
        XCTAssertNil(cafe.managerID)
        let outlook = try XCTUnwrap(e.supplyOutlook(companyID: cafe.id))
        let line = try XCTUnwrap(outlook.short.first)
        let offers = e.supplierOffers(companyID: cafe.id, good: line.good)
        XCTAssertEqual(offers.filter { $0.source == .otherPlayer }.count, 2)
        XCTAssertTrue(offers.contains { $0.source == .government })
        XCTAssertGreaterThan(e.orderShortSupplies(companyID: cafe.id).units, 0)
    }
}
