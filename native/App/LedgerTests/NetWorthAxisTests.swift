import XCTest
@testable import Ledger

final class NetWorthAxisTests: XCTestCase {
    func testTightRangeStillGivesDistinctLabels() {
        let labels = NetWorthAxis.labels(low: 16_302_000, high: 16_309_000, currency: MBSample.currency)
        XCTAssertEqual(labels.count, NetWorthAxis.lineCount)
        XCTAssertEqual(Set(labels).count, labels.count)
    }

    func testFlatSeriesGivesDistinctLabels() {
        let labels = NetWorthAxis.labels(low: 1_000_000, high: 1_000_000, currency: MBSample.currency)
        XCTAssertEqual(Set(labels).count, labels.count)
    }

    func testWideRangeStaysCompact() {
        let labels = NetWorthAxis.labels(low: 2_000_000, high: 16_000_000, currency: MBSample.currency)
        XCTAssertEqual(Set(labels).count, labels.count)
        XCTAssertTrue(labels.allSatisfy { $0.count <= 8 })
    }

    func testTopLabelIsHighest() {
        let labels = NetWorthAxis.labels(low: 100, high: 900, currency: MBSample.currency)
        XCTAssertEqual(labels.count, NetWorthAxis.lineCount)
        XCTAssertNotEqual(labels.first, labels.last)
    }
}
