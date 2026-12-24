import XCTest
@testable import Ledger

final class HomeDragTests: XCTestCase {
    private let heights: [HomePart: CGFloat] = [.shortcuts: 100, .profit: 130, .businesses: 200, .offer: 90]

    func testAShortPullLeavesTheOrder() {
        var layout = HomeLayout.standard
        var drag = HomeDrag(part: .businesses)
        drag.move(to: -60, in: &layout, heights: heights, spacing: 8)
        XCTAssertEqual(layout, .standard)
        XCTAssertEqual(drag.offset, -60)
    }

    func testAPullPastEveryPartPutsItFirstAndThePartStaysUnderTheFinger() {
        var layout = HomeLayout.standard
        var drag = HomeDrag(part: .businesses)
        drag.move(to: -250, in: &layout, heights: heights, spacing: 8)
        XCTAssertEqual(layout.order, [.businesses, .shortcuts, .profit, .offer])
        XCTAssertEqual(drag.offset, -250 + 138 + 108)
    }

    func testPullingBackRestoresTheOrder() {
        var layout = HomeLayout.standard
        var drag = HomeDrag(part: .businesses)
        drag.move(to: -250, in: &layout, heights: heights, spacing: 8)
        drag.move(to: 0, in: &layout, heights: heights, spacing: 8)
        XCTAssertEqual(layout.order, HomeLayout.standard.order)
        XCTAssertEqual(drag.offset, 0)
    }
}
