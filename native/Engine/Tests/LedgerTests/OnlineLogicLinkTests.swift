import XCTest
import OnlineLogic

final class OnlineLogicLinkTests: XCTestCase {
    func testFastReplyIsOnline() {
        var m = LinkMachine()
        XCTAssertEqual(m.observe(.reply(seconds: 0.3)), .online)
    }

    func testSlowAfterTwoMiddlingReplies() {
        var m = LinkMachine()
        XCTAssertEqual(m.observe(.reply(seconds: 2)), .online)
        XCTAssertEqual(m.observe(.reply(seconds: 2)), .slow)
        XCTAssertEqual(m.observe(.reply(seconds: 0.5)), .online)
    }

    func testVerySlowReplyIsSlowAtOnce() {
        var m = LinkMachine()
        XCTAssertEqual(m.observe(.reply(seconds: 3)), .slow)
    }

    func testOfflineAfterTwoConnectFailures() {
        var m = LinkMachine()
        XCTAssertEqual(m.observe(.failure(connect: true)), .online)
        XCTAssertEqual(m.observe(.failure(connect: true)), .offline)
    }

    func testTimeoutNeverMakesOffline() {
        var m = LinkMachine()
        for _ in 0..<4 { XCTAssertEqual(m.observe(.failure(connect: false)), .slow) }
    }

    func testPathLossAndReturn() {
        var m = LinkMachine()
        XCTAssertEqual(m.observe(.path(satisfied: false, constrained: false)), .offline)
        XCTAssertEqual(m.observe(.path(satisfied: true, constrained: true)), .reconnecting)
        XCTAssertTrue(m.constrained)
        XCTAssertEqual(m.observe(.reply(seconds: 0.4)), .online)
    }

    func testFailedProbeReturnsToOffline() {
        var m = LinkMachine()
        _ = m.observe(.path(satisfied: false, constrained: false))
        XCTAssertEqual(m.observe(.probeStarted), .reconnecting)
        XCTAssertEqual(m.observe(.failure(connect: true)), .offline)
    }

    func testBackgroundFreezes() {
        var m = LinkMachine()
        _ = m.observe(.background)
        XCTAssertEqual(m.observe(.path(satisfied: false, constrained: false)), .online)
        XCTAssertEqual(m.observe(.foreground), .online)
        _ = m.observe(.path(satisfied: false, constrained: false))
        _ = m.observe(.background)
        XCTAssertEqual(m.observe(.foreground), .reconnecting)
    }

    func testProbeDelayBounds() {
        XCTAssertEqual(LinkMachine.probeDelay(failures: 0, random: 1), 1)
        XCTAssertEqual(LinkMachine.probeDelay(failures: 10, random: 1), 30)
        XCTAssertEqual(LinkMachine.probeDelay(failures: 10, random: 0), 0)
    }
}
