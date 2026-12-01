import XCTest
@testable import SaveSystem

final class SaveSummaryTests: XCTestCase {
    func testOldSummaryDecodes() throws {
        let json = #"{"playerName":"A","countryCode":"GB","week":3,"netWorth":1200,"companies":1,"savedAt":0}"#
        let s = try JSONDecoder().decode(SaveSummary.self, from: Data(json.utf8))
        XCTAssertNil(s.companyName)
        XCTAssertNil(s.day)
        XCTAssertNil(s.trend)
        XCTAssertEqual(s.week, 3)
    }

    func testSummaryRoundTrips() throws {
        let s = SaveSummary(playerName: "A", countryCode: "GB", week: 3, netWorth: 1200, companies: 1, savedAt: Date(timeIntervalSince1970: 0), companyName: "Hughes Ltd", day: 4, trend: [1, 2, 3])
        let back = try JSONDecoder().decode(SaveSummary.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }
}
