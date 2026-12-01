import XCTest
import OnlineLogic
import SwiftUI
@testable import Ledger

@MainActor
final class FakeLiveSocket: LiveSocketing {
    let events: AsyncStream<RealtimeEvent>
    let continuation: AsyncStream<RealtimeEvent>.Continuation
    private(set) var joins: [[LiveTopic]] = []
    private(set) var closed = false

    init() {
        let pair = AsyncStream<RealtimeEvent>.makeStream()
        events = pair.stream
        continuation = pair.continuation
    }

    func connect(token: String) {}
    func join(topics: [LiveTopic]) { joins.append(topics) }
    func joinThread(_ key: String) {}
    func leaveThread(_ key: String) {}
    func sendTyping(thread: String, from: String) {}
    func updateToken(_ token: String) {}
    func close() {
        closed = true
        continuation.finish()
    }
}

@MainActor
final class LiveHarness {
    var sockets: [FakeLiveSocket] = []
    var clock = 100.0
    var batches: [LiveBatch] = []
    var fetches: [Int?] = []
    private var waiting: [(seconds: Double, resume: UnsafeContinuation<Void, Never>)] = []
    let live: OnlineLive

    init() {
        let box = Box()
        var deps = LiveDependencies.live
        deps.accountID = { "me" }
        deps.token = { "token" }
        deps.quality = { .online }
        deps.constrained = { false }
        deps.lowPower = { false }
        deps.random = { 0.5 }
        deps.now = { box.harness?.clock ?? 0 }
        deps.sleep = { seconds in
            await withUnsafeContinuation { continuation in
                Task { @MainActor in box.harness?.waiting.append((seconds, continuation)) }
            }
        }
        deps.makeSocket = {
            let socket = FakeLiveSocket()
            box.harness?.sockets.append(socket)
            return socket
        }
        deps.fetch = { after, _ in
            box.harness?.fetches.append(after)
            guard let harness = box.harness, !harness.batches.isEmpty else {
                return LiveBatch(cursor: 0, events: [], reset: false, now: 0)
            }
            return harness.batches.removeFirst()
        }
        live = OnlineLive(dependencies: deps)
        box.harness = self
    }

    final class Box: @unchecked Sendable {
        weak var harness: LiveHarness?
    }

    var pendingSleeps: [Double] { waiting.map(\.seconds) }

    func release(upTo limit: Double) async {
        await settle()
        let ready = waiting.filter { $0.seconds <= limit }
        waiting.removeAll { $0.seconds <= limit }
        for item in ready { item.resume.resume() }
        await settle()
    }

    func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }
}

@MainActor
final class OnlineLiveTests: XCTestCase {
    func testTwoTicketsOnAuctionsJoinOnceWithOneTopic() async {
        let h = LiveHarness()
        let a = h.live.subscribe([.auctions], screen: .auctions, owner: "a") { _ in }
        let b = h.live.subscribe([.auctions], screen: .auctions, owner: "b") { _ in }
        await h.settle()
        XCTAssertEqual(h.sockets.count, 1)
        XCTAssertEqual(h.sockets[0].joins.count, 1)
        XCTAssertEqual(Set(h.sockets[0].joins[0]), [.auctions, .user("me")])
        h.live.unsubscribe(a)
        h.live.unsubscribe(b)
    }

    func testLastUnsubscribeClosesTheSocket() async {
        let h = LiveHarness()
        let a = h.live.subscribe([.auctions], screen: .auctions, owner: "a") { _ in }
        let b = h.live.subscribe([.auctions], screen: .auctions, owner: "b") { _ in }
        await h.settle()
        h.live.unsubscribe(a)
        XCTAssertFalse(h.sockets[0].closed)
        h.live.unsubscribe(b)
        XCTAssertTrue(h.sockets[0].closed)
    }

    func testThreeFailedJoinsSwitchToPolling() async {
        let h = LiveHarness()
        let t = h.live.subscribe([.auctions], screen: .auctions, owner: "a") { _ in }
        await h.settle()
        h.live.handle(.closed)
        h.live.handle(.closed)
        h.live.handle(.closed)
        XCTAssertTrue(h.live.socketDown)
        XCTAssertEqual(h.live.pollInterval, 3)
        h.live.unsubscribe(t)
        let other = h.live.subscribe([.news], screen: .other, owner: "b") { _ in }
        XCTAssertEqual(h.live.pollInterval, 15)
        h.live.unsubscribe(other)
    }

    func testResetReachesTheHandler() async {
        let h = LiveHarness()
        var seen: [LiveEvent] = []
        let t = h.live.subscribe([.auctions], screen: .auctions, owner: "a") { seen.append($0) }
        await h.settle()
        h.batches = [LiveBatch(cursor: 5, events: [], reset: false, now: 0)]
        await h.live.pollOnce()
        XCTAssertEqual(h.live.cursor, 5)
        XCTAssertTrue(seen.isEmpty)
        h.clock += 10
        h.batches = [LiveBatch(cursor: 90, events: [], reset: true, now: 0)]
        await h.live.pollOnce()
        XCTAssertEqual(seen.filter(\.isReset).count, 1)
        h.live.unsubscribe(t)
    }

    func testTwoEventsInsideTheWindowGiveOneTrailingRefetch() async {
        let h = LiveHarness()
        var seen: [String] = []
        let t = h.live.subscribe([.auctions], screen: .auctions, owner: "a") { seen.append($0.ref) }
        await h.settle()
        h.live.handle(.row(LiveRow(id: 1, topic: "auctions", kind: "bid", ref: "one")))
        h.clock += 0.2
        h.live.handle(.row(LiveRow(id: 2, topic: "auctions", kind: "bid", ref: "two")))
        h.clock += 0.2
        h.live.handle(.row(LiveRow(id: 3, topic: "auctions", kind: "bid", ref: "three")))
        XCTAssertEqual(seen, ["one"])
        h.clock += 1.2
        await h.release(upTo: 1.5)
        XCTAssertEqual(seen, ["one", "three"])
        XCTAssertEqual(h.live.cursor, 3)
        h.live.unsubscribe(t)
    }

    func testBackgroundStopsAllTimers() async {
        let h = LiveHarness()
        let t = h.live.subscribe([.auctions], screen: .auctions, owner: "a") { _ in }
        await h.settle()
        h.live.handle(.joined)
        XCTAssertNotNil(h.live.environment.foreground ? LiveCadence.safetyRefetch(h.live.environment) : nil)
        h.live.setScene(.background)
        XCTAssertNil(LiveCadence.pollInterval(h.live.environment))
        XCTAssertNil(LiveCadence.safetyRefetch(h.live.environment))
        await h.release(upTo: 20)
        XCTAssertTrue(h.sockets[0].closed)
        h.live.unsubscribe(t)
    }
}
