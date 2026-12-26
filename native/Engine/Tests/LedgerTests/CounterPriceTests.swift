import XCTest
@testable import PlayerMarket

final class CounterPriceTests: XCTestCase {
    func testBothEndsOfTheRangeCanBeSent() throws {
        let range = try XCTUnwrap(CounterPrice.range(offer: 125_000, asking: 139_000))
        XCTAssertEqual(range, 126_000...138_000)
        XCTAssertGreaterThan(range.lowerBound, 125_000)
        XCTAssertLessThan(range.upperBound, 139_000)
    }

    func testTheSuggestedPriceSitsBetween() {
        XCTAssertEqual(CounterPrice.suggested(offer: 125_000, asking: 139_000), 132_000)
    }

    func testNoRoomMeansNoPriceToName() {
        XCTAssertNil(CounterPrice.range(offer: 100, asking: 101))
        XCTAssertNil(CounterPrice.suggested(offer: 100, asking: 101))
    }

    func testSmallPricesStepByOne() {
        XCTAssertEqual(CounterPrice.step(asking: 40), 1)
        XCTAssertEqual(CounterPrice.range(offer: 30, asking: 40), 31...39)
    }
}
