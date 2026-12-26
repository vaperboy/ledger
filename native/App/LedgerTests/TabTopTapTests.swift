import XCTest
@testable import Ledger

@MainActor
final class TabTopTapTests: XCTestCase {
    func testTappingTheOpenTabAtItsRootAsksForTheTop() {
        let store = GameStore()
        let open: AppTab = store.tab
        let before: Int = store.topTap(open)
        store.selectTab(open)
        XCTAssertEqual(store.topTap(open), before + 1)
    }

    func testTappingTheOpenTabInsideAScreenOnlyGoesBack() {
        let store = GameStore()
        let open: AppTab = store.tab
        store.setPath([.app(.market)], for: open)
        let before: Int = store.topTap(open)
        store.selectTab(open)
        XCTAssertTrue(store.path(for: open).isEmpty)
        XCTAssertEqual(store.topTap(open), before)
    }
}
