import XCTest
@testable import Ledger

@MainActor
final class PopToRootTests: XCTestCase {
    func testPoppingTheVisibleTabKeepsItsRoot() {
        let store = GameStore()
        let visible: AppTab = store.tab
        store.setPath([.app(.market)], for: visible)
        let before: Int = store.rootToken(visible)
        store.popToRoot(visible)
        XCTAssertTrue(store.path(for: visible).isEmpty)
        XCTAssertEqual(store.rootToken(visible), before)
    }

    func testResettingAnotherTabRebuildsItsRoot() {
        let store = GameStore()
        let hidden: AppTab = AppTab.allCases.first { $0 != store.tab }!
        store.setPath([.app(.market)], for: hidden)
        let before: Int = store.rootToken(hidden)
        store.popToRoot(hidden)
        XCTAssertTrue(store.path(for: hidden).isEmpty)
        XCTAssertEqual(store.rootToken(hidden), before + 1)
    }
}
