import XCTest
@testable import Ledger

final class AirStayKindTests: XCTestCase {
    func testEveryPlaceKindHasOneCategory() {
        XCTAssertEqual(StayKind.allCases.map(\.rawValue), ["Shops", "Offices", "Kitchens", "Storage", "Hotels", "Homes"])
        XCTAssertEqual(StayKind.of("shop"), .shops)
        XCTAssertEqual(StayKind.of("gym"), .shops)
        XCTAssertEqual(StayKind.of("office"), .offices)
        XCTAssertEqual(StayKind.of("clinic"), .offices)
        XCTAssertEqual(StayKind.of("kitchen"), .kitchens)
        XCTAssertEqual(StayKind.of("warehouse"), .storage)
        XCTAssertEqual(StayKind.of("industrial"), .storage)
        XCTAssertEqual(StayKind.of("yard"), .storage)
        XCTAssertEqual(StayKind.of("hotel"), .hotels)
    }
}
