import XCTest
import OnlineLogic

final class OnlineLogicQueueTests: XCTestCase {
    private func intent(_ id: String, scope: String = "s", at: Double = 0, queueable: Bool = true, op: String = "send_friend_request") -> WriteIntent {
        WriteIntent(id: id, op: op, label: id, scope: scope, createdAt: at, queueable: queueable)
    }

    func testFirstInFirstOutAndDuplicateKey() {
        var q = WriteQueue()
        XCTAssertTrue(q.enqueue(intent("a")))
        XCTAssertTrue(q.enqueue(intent("b")))
        XCTAssertFalse(q.enqueue(intent("a")))
        XCTAssertEqual(q.next(now: 0)?.id, "a")
    }

    func testCapacity() {
        var q = WriteQueue(capacity: 1)
        XCTAssertTrue(q.enqueue(intent("a")))
        XCTAssertFalse(q.enqueue(intent("b")))
    }

    func testBackoffBlocksOnlySameScope() {
        var q = WriteQueue()
        _ = q.enqueue(intent("a", scope: "friend:1"))
        _ = q.enqueue(intent("b", scope: "friend:1"))
        _ = q.enqueue(intent("c", scope: "vote:2"))
        q.settle("a", .retryLater(after: 0), now: 10, random: 1)
        XCTAssertEqual(q.items.first?.attempts, 1)
        XCTAssertEqual(q.next(now: 10)?.id, "c")
        XCTAssertEqual(q.next(now: 12)?.id, "a")
    }

    func testDroppedAfterEightAttempts() {
        var q = WriteQueue()
        _ = q.enqueue(intent("a"))
        for _ in 0..<8 { q.settle("a", .retryLater(after: 0), now: 0, random: 0) }
        XCTAssertTrue(q.items.isEmpty)
    }

    func testSettleRemoves() {
        var q = WriteQueue()
        _ = q.enqueue(intent("a"))
        q.settle("a", .sent, now: 0, random: 0)
        XCTAssertTrue(q.items.isEmpty)
    }

    func testPruneReturnsExpired() {
        var q = WriteQueue()
        _ = q.enqueue(intent("a", op: "send_friend_message"))
        _ = q.enqueue(intent("b", op: "send_friend_request"))
        let gone = q.prune(now: 7 * 3600)
        XCTAssertEqual(gone.map(\.id), ["a"])
        XCTAssertEqual(q.items.map(\.id), ["b"])
        XCTAssertEqual(q.pending(scope: "s").count, 1)
    }

    func testOnlyQueueableSurvivesEncoding() throws {
        var q = WriteQueue()
        _ = q.enqueue(intent("a"))
        _ = q.enqueue(intent("b", queueable: false))
        let data = try JSONEncoder().encode(q)
        let back = try JSONDecoder().decode(WriteQueue.self, from: data)
        XCTAssertEqual(back.items.map(\.id), ["a"])
    }
}
