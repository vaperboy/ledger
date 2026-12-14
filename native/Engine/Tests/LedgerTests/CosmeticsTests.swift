import XCTest
@testable import Simulation

final class CosmeticsTests: XCTestCase {

    func testEveryCareerBadgeIsInTheCatalogue() {
        for id in ["logo.star", "logo.coin", "logo.laurel", "logo.cup", "logo.banner", "logo.diamond", "logo.crown", "logo.skyline", "logo.bell", "logo.seal", "logo.crest"] {
            XCTAssertTrue(Cosmetics.badges.contains { $0.id == id }, id)
        }
        XCTAssertEqual(Set(Cosmetics.badges.map { $0.id }).count, Cosmetics.badges.count)
    }

    func testPercentAndClamp() {
        XCTAssertEqual(HomeProgress.percent(0.999), 99)
        XCTAssertEqual(HomeProgress.percent(1), 100)
        XCTAssertEqual(HomeProgress.percent(-3), 0)
        XCTAssertEqual(HomeProgress.percent(Double.nan), 0)
    }

    func testRunway() {
        XCTAssertEqual(HomeProgress.runwayDays(cash: [100, 90, 80, 70, 60]), 6)
        XCTAssertNil(HomeProgress.runwayDays(cash: [10, 20, 30]))
        XCTAssertNil(HomeProgress.runwayDays(cash: [5, 4]))
    }

    func testNormalised() {
        XCTAssertEqual(HomeProgress.normalised([2, 4, 6]), [0, 0.5, 1])
        XCTAssertEqual(HomeProgress.normalised([3, 3]), [0.5, 0.5])
        XCTAssertEqual(HomeProgress.normalised([]), [])
    }
}
