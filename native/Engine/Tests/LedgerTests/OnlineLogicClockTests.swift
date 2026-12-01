import XCTest
import OnlineLogic

final class OnlineLogicClockTests: XCTestCase {
    func testEmptyIsZero() {
        let c = ClockSkew()
        XCTAssertEqual(c.offset, 0)
        XCTAssertFalse(c.isOff)
    }

    func testSampleUsesHalfTheRoundTrip() {
        var c = ClockSkew()
        c.sample(serverNow: 1_000, sentAt: 990, receivedAt: 992)
        XCTAssertEqual(c.offset, 9)
        XCTAssertEqual(c.serverTime(phoneNow: 2_000), 2_009)
    }

    func testMedianIgnoresOutlier() {
        var c = ClockSkew()
        for o in [10.0, 11, 9, 600, 10] {
            c.sample(serverNow: 1_000 + o, sentAt: 1_000, receivedAt: 1_000)
        }
        XCTAssertEqual(c.offset, 10)
        XCTAssertFalse(c.isOff)
    }

    func testSlowRoundTripDropped() {
        var c = ClockSkew()
        c.sample(serverNow: 5_000, sentAt: 1_000, receivedAt: 1_006)
        XCTAssertEqual(c.offset, 0)
    }

    func testOffThreshold() {
        var c = ClockSkew()
        c.sample(serverNow: 1_000 + 180, sentAt: 1_000, receivedAt: 1_000)
        XCTAssertTrue(c.isOff)
        XCTAssertEqual(c.minutesOff, 3)
        var d = ClockSkew()
        d.sample(serverNow: 1_000 - 120, sentAt: 1_000, receivedAt: 1_000)
        XCTAssertFalse(d.isOff)
    }

    func testOnlyLastFiveKept() {
        var c = ClockSkew()
        for _ in 0..<5 { c.sample(serverNow: 1_500, sentAt: 1_000, receivedAt: 1_000) }
        for _ in 0..<5 { c.sample(serverNow: 1_001, sentAt: 1_000, receivedAt: 1_000) }
        XCTAssertEqual(c.offset, 1)
    }

    func testRequestKeyShape() {
        let k = RequestKey.make()
        XCTAssertEqual(k.count, 38)
        XCTAssertTrue(k.hasPrefix("r-"))
        XCTAssertEqual(k, k.lowercased())
        XCTAssertNotEqual(k, RequestKey.make())
        let i = Idempotent(key: k, value: 3)
        XCTAssertEqual(i.key, k)
    }
}
