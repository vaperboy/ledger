import XCTest
@testable import Ledger

final class AdminHealthTests: XCTestCase {
    func testDecodesTheServerAnswer() throws {
        let json = """
        {"from":"2026-12-01","days":[{"day":"2026-12-01","active":2,"new":1,"sessions":3}],"weeks":[{"week":"2026-11-30","active":2}],
         "items":[{"kind":"cosmetic","item":"hat","times":2,"gold":60}],"purchases":[],
         "economy":{"money":10,"gold":5,"places":4,"vacant":1,"salePrice":null,"sales":0,"rentPrice":null,"askPrice":null},"stability":null}
        """
        let health = try JSONDecoder().decode(AdminHealth.self, from: Data(json.utf8))
        XCTAssertEqual(AdminHealthSummary.economy(health.economy)[2].value, "1")
        XCTAssertEqual(AdminHealthSummary.spending(health).map(\.value), ["60 gold"])
    }

    func testActivityRowsKeepTheirGroups() {
        let activity = AdminActivity(rows: [.init(group: "Looks", title: "Listed", value: 2), .init(group: "Traffic", title: "Lawsuits", value: 1),
                                            .init(group: "Looks", title: "Sold", value: 1)])
        XCTAssertEqual(AdminHealthSummary.activity(activity).map(\.title), ["Looks", "Traffic"])
        XCTAssertEqual(AdminHealthSummary.activity(activity)[0].lines.map(\.value), ["2", "1"])
    }

    func testACityPushOpensTheMap() {
        XCTAssertEqual(PushRoute.from(category: "bid", message: nil, page: "city"), .map)
    }
}
