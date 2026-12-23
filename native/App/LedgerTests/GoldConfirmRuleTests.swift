import XCTest
import Simulation
@testable import Ledger

final class GoldConfirmRuleTests: XCTestCase {
    func testPriceOnButtonAndSmallRunsDirectly() {
        XCTAssertFalse(GoldConfirmRule.asks(price: 120, shownOnButton: true))
        XCTAssertFalse(GoldConfirmRule.asks(price: 500, shownOnButton: true))
    }

    func testLargeAmountStillAsks() {
        XCTAssertTrue(GoldConfirmRule.asks(price: 501, shownOnButton: true))
    }

    func testOpeningTenBoxesAsksAboveTheLimit() {
        let price: Int = BoxKind.elite.price
        XCTAssertGreaterThan(price * 10, GoldConfirmRule.largeAmount)
        XCTAssertTrue(BoxPlan(kind: .elite, count: 10, stock: 0, gold: price * 10).asksFirst)
        XCTAssertFalse(BoxPlan(kind: .elite, count: 10, stock: 10, gold: 0).asksFirst)
        XCTAssertEqual(BoxPlan(kind: .elite, count: 1, stock: 0, gold: price).asksFirst, price > GoldConfirmRule.largeAmount)
    }

    func testPriceNotOnButtonAsks() {
        XCTAssertTrue(GoldConfirmRule.asks(price: 50, shownOnButton: false))
    }
}
