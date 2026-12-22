import XCTest
@testable import Ledger

final class AirStayWordsTests: XCTestCase {
    func testPlacesLineCountsRentedOwnedAndHome() {
        XCTAssertEqual(StayWords.places(rented: 2, owned: 1, home: 0), "2 places rented, 1 owned")
        XCTAssertEqual(StayWords.places(rented: 1, owned: 0, home: 3), "1 place rented, 3 working from home")
    }

    func testLeaseLinePutsNoticeThenMissedThenNextRent() {
        XCTAssertEqual(StayWords.lease(noticeGiven: true, endsInDays: 12, missed: 1, nextRentInDays: 3, months: 12), "Notice given, ends in 12 days.")
        XCTAssertEqual(StayWords.lease(noticeGiven: false, endsInDays: nil, missed: 1, nextRentInDays: 3, months: 12), "1 missed payment.")
        XCTAssertEqual(StayWords.lease(noticeGiven: false, endsInDays: nil, missed: 0, nextRentInDays: 3, months: 12), "Next rent in 3 days. Term 12 months.")
    }

    func testPriceUnit() {
        XCTAssertEqual(StayWords.priceUnit(sale: true), "to buy")
        XCTAssertEqual(StayWords.priceUnit(sale: false), "a month")
    }
}
