import XCTest
@testable import Ledger

final class NavMeterTests: XCTestCase {
    func testAFrameOnTimeIsNoHitch() {
        XCTAssertEqual(NavMeter.hitch(interval: 1.0 / 120, expected: 1.0 / 120), 0)
        XCTAssertEqual(NavMeter.hitch(interval: 0.012, expected: 1.0 / 120), 0)
    }

    func testALateFrameCountsTheTimeLost() {
        XCTAssertEqual(NavMeter.hitch(interval: 0.05, expected: 0.01), 0.04, accuracy: 0.0001)
    }
}
