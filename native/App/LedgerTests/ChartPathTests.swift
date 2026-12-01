import XCTest
import SwiftUI
@testable import Ledger

final class ChartPathTests: XCTestCase {
    private let rect = CGRect(x: 0, y: 0, width: 200, height: 100)

    func testPathHasOneSegmentPerPoint() {
        let points: [Double] = (0..<12).map { Double($0 * $0) }
        var curves = 0
        var moves = 0
        MBGlowChart.path(points: points, in: rect).forEach { element in
            switch element {
            case .move: moves += 1
            case .curve: curves += 1
            default: break
            }
        }
        XCTAssertEqual(moves, 1)
        XCTAssertEqual(curves, 11)
    }

    func testFlatSeriesIsStraight() {
        let path = MBGlowChart.path(points: [5, 5, 5, 5, 5], in: rect)
        XCTAssertEqual(path.boundingRect.height, 0, accuracy: 0.0001)
    }

    func testSlotFillShare() {
        XCTAssertEqual(MBBarSlots.fillShares([100, -50, nil]), [1.0, 0.5, 0])
    }
}
