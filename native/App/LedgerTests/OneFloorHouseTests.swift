import XCTest
import Property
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

    func testEveryHouseStyleTurnsToAnotherPicture() {
        for country in ["NO", "GB", "US", "ES"] {
            let styles: [String] = CityTuning.bundled.styles(country: country).map(\.id)
            let picks: [CityHomePictures.Choice] = CityHomePictures.ranked(country: country, floorM2: 180, floors: 2, id: "\(country).a.1")
            XCTAssertGreaterThan(styles.count, 1, country)
            XCTAssertGreaterThan(picks.count, 1, country)
            let first: [CityHomePictures.Choice] = styles.compactMap {
                CityHomePictures.turned(picks, by: CityHomePictures.turn(style: $0, country: country)).first
            }
            XCTAssertEqual(Set(first.map(\.level)).count, min(styles.count, picks.count), country)
            XCTAssertEqual(CityHomePictures.turned(picks, by: CityHomePictures.turn(style: nil, country: country)), picks)
            XCTAssertTrue(first.allSatisfy { $0.storeys == 2 }, country)
        }
    }
}
