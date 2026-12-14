import XCTest
import OnlineLogic
@testable import Ledger

@MainActor
final class OnlineLinkTests: XCTestCase {
    func testPathLossIsOfflineAndReplyRecoversThroughReconnecting() {
        let link = OnlineLink(monitoring: false, holdSeconds: 0.01)
        link.observe(.path(satisfied: false, constrained: false))
        XCTAssertEqual(link.quality, .offline)
        XCTAssertFalse(link.isUsable)
        link.observe(.path(satisfied: true, constrained: false))
        XCTAssertEqual(link.quality, .reconnecting)
        link.observe(.reply(seconds: 0.2))
        XCTAssertEqual(link.quality, .online)
        XCTAssertTrue(link.canWrite)
    }

    func testSecondChangeWithinTwentySecondsPostsNoSecondToast() async {
        let center = MBEventCenter()
        let link = OnlineLink(monitoring: false, holdSeconds: 0.01)
        link.attach(center)
        link.observe(.path(satisfied: false, constrained: false))
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(center.toasts.count, 1)
        link.observe(.path(satisfied: true, constrained: false))
        link.observe(.reply(seconds: 0.2))
        link.observe(.path(satisfied: false, constrained: false))
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(center.toasts.count, 1)
    }

    func testSkewFeedsServerClock() {
        let link = OnlineLink(monitoring: false)
        let now = Date()
        link.sample(serverNow: now.timeIntervalSince1970 + 600, sentAt: now, receivedAt: now.addingTimeInterval(0.2))
        XCTAssertTrue(link.skew.isOff)
        XCTAssertGreaterThan(link.serverNow.timeIntervalSince(now), 590)
    }

    func testQuietLinkPostsNoConnectionNotes() async {
        let center = MBEventCenter()
        let link = OnlineLink(monitoring: false, holdSeconds: 0.01)
        link.attach(center)
        link.quiet = true
        link.observe(.path(satisfied: false, constrained: false))
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(center.toasts.count, 0)
        XCTAssertNil(link.notice)
    }
}
