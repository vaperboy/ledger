import XCTest
@testable import Ledger

final class OneFloorHouseTests: XCTestCase {
    func testAOneFloorHouseIsNeverDrawnWithAnUpperFloor() {
        for country in ["NO", "GB", "US", "ES"] {
            for floorM2 in [60, 120, 180, 250, 400] {
                let picks: [CityHomePictures.Choice] = CityHomePictures.ranked(country: country, floorM2: floorM2, floors: 1, id: "\(country).a.1")
                XCTAssertFalse(picks.isEmpty)
                XCTAssertTrue(picks.allSatisfy { $0.storeys == 1 }, "\(country) \(floorM2)")
            }
        }
    }
}
