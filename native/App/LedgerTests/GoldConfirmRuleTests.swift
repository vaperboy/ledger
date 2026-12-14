import XCTest
@testable import Ledger

final class GoldConfirmRuleTests: XCTestCase {
    func testPriceOnButtonAndSmallRunsDirectly() {
        XCTAssertFalse(GoldConfirmRule.asks(price: 120, shownOnButton: true))
        XCTAssertFalse(GoldConfirmRule.asks(price: 500, shownOnButton: true))
    }

    func testLargeAmountStillAsks() {
        XCTAssertTrue(GoldConfirmRule.asks(price: 501, shownOnButton: true))
    }

    func testPriceNotOnButtonAsks() {
        XCTAssertTrue(GoldConfirmRule.asks(price: 50, shownOnButton: false))
    }
}
