import XCTest
@testable import Ledger

final class SupplyDealWordsTests: XCTestCase {
    func testPlayerSupplyIsSaidInRealDays() {
        XCTAssertEqual(SupplyDealWords.every, "Every 7 real days")
        XCTAssertEqual(SupplyDealWords.unitsEvery, "Units every 7 real days")
        XCTAssertEqual(SupplyDealWords.row(30, "milk", to: "Corner Cafe"), "30 milk every 7 real days, to Corner Cafe")
        XCTAssertTrue(SupplyDealWords.next(3 * 86_400, now: Date(timeIntervalSince1970: 0)).hasPrefix("Next in 3 real days, "))
    }
}
