import XCTest
import GameCore
@testable import Ledger

@MainActor
final class ReviewsAppTests: XCTestCase {
    private func row(_ id: Int, waiting: Int) -> ReviewsCompanyRow {
        ReviewsCompanyRow(id: id, name: "", logoID: "", tradeID: "cafe", hue: "", place: "", rating: "", open: true, waiting: waiting, fresh: false)
    }

    func testTheAppOpensOnTheAskedCompany() {
        let rows: [ReviewsCompanyRow] = [row(1, waiting: 0), row(2, waiting: 1)]
        XCTAssertEqual(ReviewsAppSummary.pick(1, in: rows), 1)
        XCTAssertEqual(ReviewsAppSummary.pick(nil, in: rows), 2)
        XCTAssertEqual(ReviewsAppSummary.pick(9, in: rows), 2)
        XCTAssertNil(ReviewsAppSummary.pick(nil, in: []))
    }

    func testALinkToCustomersOpensTheReviewsAppOnThatCompany() async {
        let store = GameStore()
        store.openCompany(3, section: .customers)
        XCTAssertEqual(store.appRequest, .reviews(companyID: 3))
        XCTAssertEqual(store.path(for: store.tab), [.app(.reviews)])
    }
}
