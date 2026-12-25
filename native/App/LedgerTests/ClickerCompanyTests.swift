import XCTest
@testable import Ledger

@MainActor
final class ClickerCompanyTests: XCTestCase {
    func testADragThatStartsAtTheLeftEdgeBelongsToGoingBack() {
        XCTAssertTrue(MBEdge.belongsToBack(startX: 4))
        XCTAssertTrue(MBEdge.belongsToBack(startX: 24))
        XCTAssertFalse(MBEdge.belongsToBack(startX: 60))
    }

    func testJobsAndOffersKeepsTheCompanyColours() {
        XCTAssertEqual(NavRoute.cityServices(.company(7)).coloursOf, 7)
        XCTAssertNil(NavRoute.cityServices(.company(7)).look)
    }
}
