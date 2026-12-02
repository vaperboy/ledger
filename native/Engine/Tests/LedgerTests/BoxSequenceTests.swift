import XCTest
@testable import Simulation

final class BoxSequenceTests: XCTestCase {
    func testClimbRunsFromCommonToTheRealRarity() {
        XCTAssertEqual(BoxClimb.steps(to: .common), [.common])
        XCTAssertEqual(BoxClimb.steps(to: .rare), [.common, .rare])
        XCTAssertEqual(BoxClimb.steps(to: .epic), [.common, .rare, .epic])
        XCTAssertEqual(BoxClimb.steps(to: .legendary), [.common, .rare, .epic, .legendary])
    }

    func testClimbNeverShowsAboveTheRealRarity() {
        for real in BoxRarity.allCases {
            var last: BoxRarity = .common
            for tenth in 0...80 {
                let shown: BoxRarity = BoxClimb.shown(at: Double(tenth) / 10, to: real, step: 0.3)
                XCTAssertLessThanOrEqual(shown, real)
                XCTAssertGreaterThanOrEqual(shown, last)
                last = shown
            }
            XCTAssertEqual(last, real)
        }
    }

    func testClimbReachesEachRarityOnlyAfterItsStep() {
        XCTAssertEqual(BoxClimb.shown(at: 0, to: .legendary, step: 0.3), .common)
        XCTAssertEqual(BoxClimb.shown(at: 0.29, to: .legendary, step: 0.3), .common)
        XCTAssertEqual(BoxClimb.shown(at: 0.31, to: .legendary, step: 0.3), .rare)
        XCTAssertEqual(BoxClimb.shown(at: 0.61, to: .legendary, step: 0.3), .epic)
        XCTAssertEqual(BoxClimb.shown(at: 0.91, to: .legendary, step: 0.3), .legendary)
        XCTAssertEqual(BoxClimb.shown(at: 5, to: .rare, step: 0.3), .rare)
    }

    func testClimbDurationCountsEveryStep() {
        XCTAssertEqual(BoxClimb.duration(to: .common, step: 0.25), 0.25, accuracy: 0.0001)
        XCTAssertEqual(BoxClimb.duration(to: .legendary, step: 0.25), 1.0, accuracy: 0.0001)
    }

    func testQueueFromStockSkipsEmptyAndDisallowedKinds() {
        let queue = BoxQueue(stock: ["free": 2, "cabinet": 0, "grand": 3, "elite": 1]) { $0 != .grand }
        XCTAssertEqual(queue.lots, [.init(kind: .free, count: 2), .init(kind: .elite, count: 1)])
        XCTAssertEqual(queue.total, 3)
        XCTAssertEqual(queue.remaining, 3)
        XCTAssertEqual(queue.current, .free)
    }

    func testQueueOpensEveryBoxOnceInOrder() {
        var queue = BoxQueue(stock: ["free": 2, "cabinet": 1]) { _ in true }
        var seen: [BoxKind] = []
        while let kind = queue.current {
            seen.append(kind)
            queue.advance(by: 1)
        }
        XCTAssertEqual(seen, [.free, .free, .cabinet])
        XCTAssertTrue(queue.isEmpty)
        XCTAssertEqual(queue.opened, 3)
        XCTAssertEqual(queue.total, 3)
    }

    func testQueueBatchesStayWithinOneKindAndTheLimit() {
        var queue = BoxQueue(stock: ["free": 12, "cabinet": 4]) { _ in true }
        XCTAssertEqual(queue.batch(limit: 10), .init(kind: .free, count: 10))
        queue.advance(by: 10)
        XCTAssertEqual(queue.batch(limit: 10), .init(kind: .free, count: 2))
        queue.advance(by: 2)
        XCTAssertEqual(queue.batch(limit: 10), .init(kind: .cabinet, count: 4))
        queue.advance(by: 4)
        XCTAssertNil(queue.batch(limit: 10))
    }

    func testQueueAdvanceAcrossKindsAndPastTheEnd() {
        var queue = BoxQueue(stock: ["free": 2, "cabinet": 2]) { _ in true }
        queue.advance(by: 3)
        XCTAssertEqual(queue.lots, [.init(kind: .cabinet, count: 1)])
        XCTAssertEqual(queue.remaining, 1)
        queue.advance(by: 9)
        XCTAssertTrue(queue.isEmpty)
        queue.advance(by: -2)
        XCTAssertTrue(queue.isEmpty)
    }

    func testEmptyStockMakesAnEmptyQueue() {
        let queue = BoxQueue(stock: [:]) { _ in true }
        XCTAssertTrue(queue.isEmpty)
        XCTAssertEqual(queue.total, 0)
        XCTAssertNil(queue.current)
        XCTAssertEqual(queue.signature, "")
    }

    func testQueueSignatureTracksWhatIsLeft() {
        var queue = BoxQueue(kind: .cabinet, count: 2)
        XCTAssertEqual(queue.signature, "cabinetx2")
        queue.advance(by: 1)
        XCTAssertEqual(queue.signature, "cabinetx1")
    }
}
