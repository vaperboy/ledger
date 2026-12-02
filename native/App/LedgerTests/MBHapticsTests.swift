import XCTest
@testable import Ledger

final class MBHapticsTests: XCTestCase {
    func testSameTurnPlaysHighestPriority() {
        var gate = MBHapticGate()
        gate.request(.tick)
        gate.request(.select)
        gate.request(.pressMain)
        XCTAssertEqual(gate.flush(now: 0), .pressMain)
        XCTAssertNil(gate.flush(now: 0.1))
    }

    func testLongFeelDropsLowerPriority() {
        var gate = MBHapticGate()
        gate.request(.dayTurn)
        XCTAssertEqual(gate.flush(now: 0), .dayTurn)
        gate.request(.tick)
        XCTAssertNil(gate.flush(now: 0.5))
        gate.request(.alarm)
        XCTAssertEqual(gate.flush(now: 0.5), .alarm)
    }

    func testHoldLandEndsHoldClimb() {
        var gate = MBHapticGate()
        gate.request(.holdClimb)
        XCTAssertEqual(gate.flush(now: 0), .holdClimb)
        gate.request(.holdLand)
        XCTAssertEqual(gate.flush(now: 0.4), .holdLand)
    }

    func testHoldCancelEndsHoldClimb() {
        var gate = MBHapticGate()
        gate.request(.holdClimb)
        XCTAssertEqual(gate.flush(now: 0), .holdClimb)
        gate.request(.holdCancel)
        XCTAssertEqual(gate.flush(now: 0.2), .holdCancel)
    }

    func testEveryFeelHasValidEvents() {
        XCTAssertEqual(MBFeel.allCases.count, 44)
        for feel in MBFeel.allCases {
            let events = feel.events
            XCTAssertFalse(events.isEmpty, feel.name)
            XCTAssertEqual(events.map(\.time), events.map(\.time).sorted(), feel.name)
            for event in events {
                XCTAssertTrue((0...1).contains(event.intensity), feel.name)
                XCTAssertTrue((0...1).contains(event.sharpness), feel.name)
            }
        }
    }

    func testHoldClimbScales() {
        let half = MBFeel.holdClimb.events(scaledTo: 0.55)
        XCTAssertEqual(half.first?.end ?? 0, 0.55, accuracy: 0.0001)
    }

    func testMoneySize() {
        XCTAssertEqual(MBMoneySize.of(change: 50, netWorthBefore: 100_000), .s)
        XCTAssertNil(MBMoneySize.of(change: 5, netWorthBefore: 100_000))
    }
}
