import XCTest
import SwiftUI
@testable import Ledger

@MainActor
final class SheetSwipeBackTests: XCTestCase {
    func testAFullPageSheetGoesBackOnASwipeFromTheLeftEdgeOnly() {
        XCTAssertTrue(MBSheet<EmptyView>.swipesBack(startX: 4, move: CGSize(width: 120, height: 10)))
        XCTAssertFalse(MBSheet<EmptyView>.swipesBack(startX: 180, move: CGSize(width: 120, height: 10)))
        XCTAssertFalse(MBSheet<EmptyView>.swipesBack(startX: 4, move: CGSize(width: 30, height: 2)))
        XCTAssertFalse(MBSheet<EmptyView>.swipesBack(startX: 4, move: CGSize(width: 70, height: 200)))
    }
}
