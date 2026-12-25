import XCTest
import GameCore
@testable import Ledger

final class DayReportNewsTests: XCTestCase {
    private func celebration(_ id: Int, _ kind: String, _ title: String) -> Celebration {
        Celebration(id: id, kind: kind, title: title, detail: "", reward: "", week: 1)
    }

    func testOneFullScreenPerDayAndTheRestOnTheReport() {
        let day = [celebration(1, "trophy", "A steady trade"), celebration(2, "milestone", "Level 5"), celebration(3, "milestone", "New rank: Trader")]
        let split = DayReportSummary.split(day)
        XCTAssertEqual(split.featured.map(\.id), [2])
        XCTAssertEqual(split.listed.map(\.id), [1, 3])
    }

    func testATrophyIsFeaturedWhenNoLevelWasGained() {
        let split = DayReportSummary.split([celebration(1, "milestone", "First profitable month"), celebration(2, "trophy", "A team that pays")])
        XCTAssertEqual(split.featured.map(\.id), [2])
        XCTAssertEqual(split.listed.map(\.id), [1])
    }

    func testAQuietDayHasNothingToShow() {
        let split = DayReportSummary.split([])
        XCTAssertTrue(split.featured.isEmpty)
        XCTAssertTrue(split.listed.isEmpty)
    }
}
