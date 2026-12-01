import XCTest
import OnlineLogic

final class OnlineLogicCadenceTests: XCTestCase {
    private func env(socket: Bool = false, fg: Bool = true, low: Bool = false, con: Bool = false, screen: LiveScreenKind = .auctions) -> LiveEnvironment {
        LiveEnvironment(socketUp: socket, foreground: fg, lowPower: low, constrained: con, screen: screen)
    }

    func testPollInterval() {
        XCTAssertEqual(LiveCadence.pollInterval(env()), 3)
        XCTAssertEqual(LiveCadence.pollInterval(env(screen: .marketOrExchange)), 6)
        XCTAssertEqual(LiveCadence.pollInterval(env(screen: .other)), 15)
        XCTAssertEqual(LiveCadence.pollInterval(env(low: true, con: true)), 18)
        XCTAssertNil(LiveCadence.pollInterval(env(socket: true)))
        XCTAssertNil(LiveCadence.pollInterval(env(fg: false)))
        XCTAssertNil(LiveCadence.pollInterval(env(screen: .none)))
    }

    func testSafetyRefetch() {
        XCTAssertEqual(LiveCadence.safetyRefetch(env()), 60)
        XCTAssertEqual(LiveCadence.safetyRefetch(env(screen: .other)), 120)
        XCTAssertEqual(LiveCadence.safetyRefetch(env(low: true)), 180)
        XCTAssertNil(LiveCadence.safetyRefetch(env(fg: false)))
    }

    func testCoalesceAndTopics() {
        XCTAssertTrue(LiveCadence.coalesce(lastRefetch: 0, now: 1.5))
        XCTAssertFalse(LiveCadence.coalesce(lastRefetch: 0, now: 1.4))
        XCTAssertEqual(LiveTopic.exchangeBook("x").wire, "exchange:x")
        XCTAssertEqual(LiveTopic.user("u").wire, "u:u")
        XCTAssertEqual(LiveTopic.auctions.wire, "auctions")
    }

    func testDiff() {
        let out = LiveDiff.changed(old: [1: 1, 2: 2, 3: 3], new: [1: 1, 2: 9, 3: 8, 4: 4, 5: 5], order: [5, 4, 3, 2, 1], limit: 3)
        XCTAssertEqual(out, [5, 4, 3])
        XCTAssertEqual(LiveDiff.changed(old: [1: 1], new: [1: 1]), [])
    }
}
