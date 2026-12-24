import XCTest
import Countries
@testable import Ledger

@MainActor
final class AdminUsageSummaryTests: XCTestCase {
    func testReturnRatesCountOnlyCohortsOldEnough() {
        let retention = AdminRetention(cohorts: [.init(day: "a", size: 10, d1: 5, d7: 2, d30: nil), .init(day: "b", size: 10, d1: 1, d7: nil, d30: nil)])
        XCTAssertEqual(AdminUsageSummary.returning(retention).map(\.value), [Figures.percent(0.3, decimals: 0), Figures.percent(0.2, decimals: 0), "\u{2013}"])
    }

    func testFeaturesCompareThisWeekWithTheLast() throws {
        let usage = AdminUsage(rows: [.init(week: "2027-01-04", metric: "home_sold", key: "", value: 2),
                                      .init(week: "2027-01-11", metric: "home_sold", key: "", value: 3),
                                      .init(week: "2027-01-11", metric: "push_open", key: "sale", value: 4)])
        let groups = AdminUsageSummary.features(usage)
        let sold = try XCTUnwrap(groups.first { $0.title == "Homes" }?.lines.first { $0.title == "Homes sold" })
        XCTAssertEqual(sold.value, "3")
        XCTAssertEqual(sold.detail, "2 the week before")
        XCTAssertEqual(groups.first { $0.title == "Notifications" }?.lines.first { $0.title == "Opened: sale" }?.value, "4")
    }
}
