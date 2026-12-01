import Foundation
import XCTest
@testable import Ledger

@MainActor
final class MBRollingFigureTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000)

    func testChangesWithinThreeHundredMillisecondsMergeIntoOneDelta() {
        var deltas = MBRollingFigure.appending(10, to: [], at: start)
        deltas = MBRollingFigure.appending(5, to: deltas, at: start.addingTimeInterval(0.2))
        XCTAssertEqual(deltas.count, 1)
        XCTAssertEqual(deltas[0].amount, 15, accuracy: 0.0001)
    }

    func testChangesFourHundredMillisecondsApartStaySeparate() {
        var deltas = MBRollingFigure.appending(10, to: [], at: start)
        deltas = MBRollingFigure.appending(5, to: deltas, at: start.addingTimeInterval(0.4))
        XCTAssertEqual(deltas.count, 2)
        XCTAssertEqual(deltas[0].amount, 10, accuracy: 0.0001)
        XCTAssertEqual(deltas[1].amount, 5, accuracy: 0.0001)
    }

    func testMoneySizeFollowsShareOfNetWorth() {
        XCTAssertNil(MBMoneySize.of(change: 0, netWorthBefore: 1_000))
        XCTAssertEqual(MBMoneySize.of(change: 0.5, netWorthBefore: 1_000), .s)
        XCTAssertEqual(MBMoneySize.of(change: 5, netWorthBefore: 1_000), .m)
        XCTAssertEqual(MBMoneySize.of(change: -30, netWorthBefore: 1_000), .l)
        XCTAssertEqual(MBMoneySize.of(change: 100, netWorthBefore: 1_000), .xl)
    }
}
