import XCTest
import GameCore
@testable import Ledger

final class DayReportRowsTests: XCTestCase {
    func testEveryRowStartsClosed() {
        let rows = DayReportOpenRows()
        XCTAssertFalse(rows.isOpen("revenue"))
        XCTAssertFalse(rows.isOpen("wages"))
    }

    func testATapOpensARowAndAnotherTapClosesIt() {
        var rows = DayReportOpenRows()
        rows.toggle("revenue")
        XCTAssertTrue(rows.isOpen("revenue"))
        XCTAssertFalse(rows.isOpen("wages"))
        rows.toggle("revenue")
        XCTAssertFalse(rows.isOpen("revenue"))
    }

    func testRowsOpenIndependently() {
        var rows = DayReportOpenRows()
        rows.toggle("revenue")
        rows.toggle("wages")
        rows.toggle("revenue")
        XCTAssertFalse(rows.isOpen("revenue"))
        XCTAssertTrue(rows.isOpen("wages"))
    }
}
