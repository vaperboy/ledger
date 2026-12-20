import Countries
import XCTest
import Finance

final class RunwayWindowTests: XCTestCase {
    func testOnlyARunwayWithinAYearIsShown() {
        XCTAssertNil(CompanyFigures.runwayWithinYear(nil))
        XCTAssertNil(CompanyFigures.runwayWithinYear(4_884_136))
        XCTAssertNil(CompanyFigures.runwayWithinYear(52.5))
        XCTAssertNil(CompanyFigures.runwayWithinYear(.infinity))
        XCTAssertEqual(CompanyFigures.runwayWithinYear(52), 52)
        XCTAssertEqual(CompanyFigures.runwayWithinYear(10.6), 10)
        XCTAssertEqual(CompanyFigures.runwayWithinYear(0), 0)
    }
}
