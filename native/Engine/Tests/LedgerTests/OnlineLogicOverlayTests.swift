import XCTest
import OnlineLogic

final class OnlineLogicOverlayTests: XCTestCase {
    func testBeginIgnoresDuplicateAndSumsFigures() {
        var l = OverlayLedger()
        l.begin(Overlay(id: "1", scope: "auction:9", kind: .figure(delta: 5), startedAt: 0))
        l.begin(Overlay(id: "1", scope: "auction:9", kind: .figure(delta: 5), startedAt: 0))
        l.begin(Overlay(id: "2", scope: "auction:9", kind: .figure(delta: 2), startedAt: 0))
        l.begin(Overlay(id: "3", scope: "auction:9", kind: .mark("x"), startedAt: 0))
        XCTAssertEqual(l.all.count, 3)
        XCTAssertEqual(l.figureDelta(scope: "auction:9"), 7)
        XCTAssertTrue(l.isPending(scope: "auction:9"))
        XCTAssertFalse(l.isPending(scope: "other"))
    }

    func testConfirmDrops() {
        var l = OverlayLedger()
        l.begin(Overlay(id: "1", scope: "s", kind: .insert, startedAt: 0))
        l.confirm("1")
        XCTAssertTrue(l.all.isEmpty)
    }

    func testRollBackOnceOnly() {
        var l = OverlayLedger()
        l.begin(Overlay(id: "1", scope: "s", kind: .remove, startedAt: 0))
        let note = l.rollBack("1", reason: "r")
        XCTAssertEqual(note, RollbackNote(scope: "s", reason: "r", id: "1"))
        XCTAssertNil(l.rollBack("1", reason: "r"))
    }

    func testStale() {
        var l = OverlayLedger()
        l.begin(Overlay(id: "1", scope: "s", kind: .hold(3), startedAt: 0))
        l.begin(Overlay(id: "2", scope: "s", kind: .hold(3), startedAt: 50))
        let old = l.stale(now: 60, olderThan: 30)
        XCTAssertEqual(old.map(\.id), ["1"])
        XCTAssertEqual(l.overlays(scope: "s").map(\.id), ["2"])
    }
}
