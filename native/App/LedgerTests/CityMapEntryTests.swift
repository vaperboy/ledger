import XCTest
@testable import Ledger

@MainActor
final class CityMapEntryTests: XCTestCase {
    func testComingBackToTheSameCityDoesNotMoveTheMapOrFetchAgain() {
        var entry = CityMapEntry()
        let key = CityKey(countryCode: "UK", cityID: "london")
        let other = CityKey(countryCode: "UK", cityID: "leeds")
        let now = Date()
        XCTAssertTrue(entry.aims(key))
        XCTAssertTrue(entry.fetches("a", now: now))
        XCTAssertFalse(entry.aims(key))
        XCTAssertFalse(entry.fetches("a", now: now.addingTimeInterval(5)))
        XCTAssertTrue(entry.fetches("b", now: now.addingTimeInterval(6)))
        XCTAssertTrue(entry.fetches("b", now: now.addingTimeInterval(7 + CityMapEntry.refreshGap)))
        entry.interrupted()
        XCTAssertTrue(entry.fetches("b", now: now.addingTimeInterval(8 + CityMapEntry.refreshGap)))
        XCTAssertTrue(entry.aims(other))
    }
}
