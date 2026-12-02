import XCTest
import Simulation
@testable import Ledger

@MainActor
final class BoxStageQueueTests: XCTestCase {
    func testOpenAllStartsOnTheFirstStockedKindAndRunsOnItsOwn() {
        let queue = BoxQueue(stock: ["free": 2, "cabinet": 1]) { _ in true }
        let model = BoxStageModel(request: .all(queue))
        XCTAssertEqual(model.kind, .free)
        XCTAssertTrue(model.auto)
        XCTAssertTrue(model.running)
        XCTAssertEqual(model.queue.total, 3)
        XCTAssertEqual(model.queue.remaining, 3)
    }

    func testBundleKeepsHoldPerBox() {
        let model = BoxStageModel(request: .bundle(.cabinet, total: 2))
        XCTAssertFalse(model.auto)
        XCTAssertFalse(model.running)
        XCTAssertTrue(model.sequenced)
        XCTAssertEqual(model.queue.total, 2)
    }

    func testSingleOpeningIsNotASequence() {
        let model = BoxStageModel(request: .open(.free, count: 1))
        XCTAssertFalse(model.sequenced)
        XCTAssertFalse(model.running)
        XCTAssertNil(model.glow)
    }

    func testArrivingBoxesAdvancesTheQueueAndSkipsTheSummaryRebank() {
        let queue = BoxQueue(stock: ["free": 2]) { _ in true }
        let model = BoxStageModel(request: .all(queue))
        let one = BoxResult(rarity: .rare, content: .gold(5, doubled: false), guaranteed: false)
        model.arrive([one], completed: [])
        XCTAssertEqual(model.queue.remaining, 1)
        model.arrive([one], completed: [])
        XCTAssertEqual(model.queue.remaining, 0)
        model.arrive([one, one], completed: [], banking: false)
        XCTAssertEqual(model.queue.remaining, 0)
        XCTAssertEqual(model.results.count, 2)
    }

    func testArrivalClearsTheClimbColour() {
        let model = BoxStageModel(request: .open(.free, count: 1))
        model.climbRarity = .epic
        XCTAssertNotNil(model.glow)
        model.arrive([BoxResult(rarity: .common, content: .gold(1, doubled: false), guaranteed: false)], completed: [])
        XCTAssertNil(model.glow)
    }

    func testRequestIdsSeparateQueues() {
        let a = BoxStageRequest.all(BoxQueue(kind: .free, count: 2))
        let b = BoxStageRequest.all(BoxQueue(kind: .free, count: 3))
        XCTAssertNotEqual(a, b)
        XCTAssertEqual(a, BoxStageRequest.all(BoxQueue(kind: .free, count: 2)))
    }
}
