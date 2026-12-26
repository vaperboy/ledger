import XCTest
import Property
@testable import Ledger

final class OneFloorHouseTests: XCTestCase {
    func testAOneFloorHouseIsNeverDrawnWithAnUpperFloor() {
        for country in ["NO", "UK", "US", "ES"] {
            for floorM2 in [60, 120, 180, 250, 400] {
                let picks: [CityHomePictures.Choice] = CityHomePictures.ranked(country: country, floorM2: floorM2, floors: 1, id: "\(country).a.1")
                XCTAssertFalse(picks.isEmpty)
                XCTAssertTrue(picks.allSatisfy { $0.storeys == 1 }, "\(country) \(floorM2)")
            }
        }
    }

    func testEveryHouseStyleTurnsToAnotherPicture() {
        for country in ["NO", "UK", "US", "ES"] {
            let styles: [String] = CityTuning.bundled.styles(country: country).map(\.id)
            let picks: [CityHomePictures.Choice] = CityHomePictures.ranked(country: country, floorM2: 180, floors: 2, id: "\(country).a.1")
            XCTAssertGreaterThan(styles.count, 1, country)
            XCTAssertGreaterThan(picks.count, 1, country)
            let first: [CityHomePictures.Choice] = styles.compactMap {
                CityHomePictures.turned(picks, by: CityHomePictures.turn(style: $0, base: nil, country: country)).first
            }
            XCTAssertEqual(Set(first.map(\.level)).count, min(styles.count, picks.count), country)
            XCTAssertEqual(CityHomePictures.turned(picks, by: CityHomePictures.turn(style: nil, base: nil, country: country)), picks)
            XCTAssertTrue(first.allSatisfy { $0.storeys == 2 }, country)
        }
    }

    func testAOneFloorHouseLooksDifferentInEveryStyle() {
        for country in ["NO", "GB", "UK", "US", "ES", "FR"] {
            let styles: [String] = CityTuning.bundled.styles(country: country).map(\.id)
            for base in styles {
                let picks: [CityHomePictures.Choice] = CityHomePictures.ranked(country: country, floorM2: 100, floors: 1, id: "\(country).a.1")
                let shown: [CityHomePictures.Choice] = styles.compactMap {
                    CityHomePictures.turned(picks, by: CityHomePictures.turn(style: $0, base: base, country: country)).first
                }
                XCTAssertEqual(Set(shown.map { BuildingComposer.homeFamily($0.country) + "\($0.level)" }).count, min(styles.count, 5), "\(country) from \(base)")
                XCTAssertTrue(shown.allSatisfy { $0.storeys == 1 }, country)
                XCTAssertEqual(CityHomePictures.turn(style: base, base: base, country: country), 0)
            }
        }
    }

    func testAStyleSavedInTheCityIsTheOneDrawn() {
        XCTAssertEqual(CityHomePictures.worn(listed: "tudor", built: "georgian", base: "victorian"), "tudor")
        XCTAssertEqual(CityHomePictures.worn(listed: "victorian", built: "georgian", base: "victorian"), "victorian")
        XCTAssertEqual(CityHomePictures.worn(listed: nil, built: "georgian", base: "victorian"), "georgian")
        XCTAssertEqual(CityHomePictures.worn(listed: nil, built: nil, base: "victorian"), "victorian")
    }

    func testAHouseIsNeverDrawnMuchLargerThanItIs() {
        for country in ["NO", "UK", "US", "ES"] {
            for index in 0..<40 {
                let first: CityHomePictures.Choice? = CityHomePictures.ranked(country: country, floorM2: 200, floors: 2, id: "\(country).a.\(index)").first
                XCTAssertLessThanOrEqual(first?.level ?? 0, 4, "\(country) \(index)")
            }
        }
    }

    func testThePagesOfOneBuildingShareOneLook() {
        let looks: [MBAppLook?] = [NavRoute.building(1).look, NavRoute.rentBuilding(1).look, NavRoute.extendBuilding(1).look, NavRoute.ownBuilding("a", .style).look]
        XCTAssertTrue(looks.allSatisfy { $0?.id == MBAppLook.place().id })
        XCTAssertEqual(MBAppLook.place(at: Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()).id, "plotDay")
        XCTAssertEqual(MBAppLook.place(at: Calendar.current.date(bySettingHour: 23, minute: 0, second: 0, of: Date()) ?? Date()).id, "plotNight")
    }

    func testEveryBuildingPageHasTheDayAndNightLook() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger/Features/Build/BuildKit.swift")
        let text: String = try String(contentsOf: folder, encoding: .utf8)
        let start = try XCTUnwrap(text.range(of: "struct BuildPageModifier"))
        XCTAssertTrue(text[start.lowerBound...].prefix(400).contains(".mbDayNightLook()"))
    }
}
