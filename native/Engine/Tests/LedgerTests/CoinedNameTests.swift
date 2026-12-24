import XCTest
@testable import Businesses

final class CoinedNameTests: XCTestCase {
    func testLongWordsAreCutWhereTheyCanBeRead() {
        XCTAssertEqual(PlaceNames.joined("Highland", "field"), "Highfield")
        XCTAssertEqual(PlaceNames.joined("Midland", "stone"), "Midstone")
        XCTAssertEqual(PlaceNames.joined("Cotswold", "gate"), "Cotsgate")
        XCTAssertEqual(PlaceNames.joined("Kingfisher", "wood"), "Kingwood")
        XCTAssertEqual(PlaceNames.joined("Lone Star", "ridge"), "Loneridge")
        XCTAssertEqual(PlaceNames.joined("Vestland", "vik"), "Vestvik")
    }

    func testShortWordsStayWhole() {
        XCTAssertEqual(PlaceNames.joined("Albion", "stone"), "Albionstone")
        XCTAssertEqual(PlaceNames.joined("Oak", "stone"), "Oakstone")
    }
}
