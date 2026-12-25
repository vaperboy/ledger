import XCTest
@testable import Ledger

final class OneFloorHouseTests: XCTestCase {
    func testAOneFloorHouseIsNeverDrawnWithAnUpperFloor() {
        for country in ["NO", "GB", "US", "ES"] {
            for floorM2 in [60, 120, 180, 250, 400] {
                let key: String = BuildingComposer.homeKey(country: country, floorM2: floorM2, floors: 1)
                XCTAssertTrue(["home.nordic.1", "home.usa.1", "home.usa.2", "home.warm.1", "home.warm.2"].contains(key), "\(country) \(floorM2) \(key)")
            }
        }
        XCTAssertEqual(BuildingComposer.homeKey(country: "NO", floorM2: 250, floors: 2), "home.nordic.4")
    }
}
