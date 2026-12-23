import XCTest
@testable import Ledger

final class PlateInsetsTests: XCTestCase {
    func testEveryPlateHasRoomForAName() {
        XCTAssertGreaterThanOrEqual(PlateInsets.table.count, 29)
        for (stem, inset) in PlateInsets.table {
            XCTAssertGreaterThan(1 - inset.leading - inset.trailing, 0.3, stem)
            XCTAssertGreaterThan(1 - inset.top - inset.bottom, 0.12, stem)
        }
    }

    func testAreaIsMeasuredInsideTheVisiblePlate() {
        let inset = PlateInsets(top: 0.3, leading: 0.2, bottom: 0.3, trailing: 0.2)
        let area: CGRect = inset.area(in: CGRect(x: 0.1, y: 0.25, width: 0.8, height: 0.5))
        XCTAssertEqual(area.minX, 0.125, accuracy: 0.001)
        XCTAssertEqual(area.width, 0.75, accuracy: 0.001)
        XCTAssertEqual(area.minY, 0.1, accuracy: 0.001)
        XCTAssertEqual(area.height, 0.8, accuracy: 0.001)
    }
}
