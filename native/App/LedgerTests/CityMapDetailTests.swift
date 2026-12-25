import XCTest
import CoreGraphics
@testable import Ledger

final class CityMapDetailTests: XCTestCase {
    func testWholeCityAreaAndStreetShowMoreAsYouComeCloser() {
        XCTAssertEqual(CityMapDetail.of(zoom: 0.1), .city)
        XCTAssertEqual(CityMapDetail.of(zoom: 0.7), .area)
        XCTAssertEqual(CityMapDetail.of(zoom: 1.2), .area)
        XCTAssertEqual(CityMapDetail.of(zoom: 1.6), .street)
        XCTAssertNil(CityMapDetail.pinRank(zoom: 0.2))
        XCTAssertEqual(CityMapDetail.pinRank(zoom: 0.6), 0)
        XCTAssertEqual(CityMapDetail.pinRank(zoom: 1.0), 1)
        XCTAssertEqual(CityMapDetail.pinRank(zoom: 2.0), 2)
    }

    func testCrowdedPriceTagsThinOutAndOwnPlacesAlwaysShow() {
        let crowd = (0..<50).map { CityMapPin(at: CGPoint(x: Double($0), y: 0), text: "1M", kind: .plot, rank: 2) }
        let mine = CityMapPin(at: .zero, text: "", kind: .home, rank: 2)
        let ranked = CityMapPin.ranked(crowd + [mine])
        XCTAssertEqual(ranked.filter { $0.rank == 0 && $0.kind == .plot }.count, 1)
        XCTAssertEqual(ranked.last?.rank, 0)
    }

    func testHeatIsGatheredIntoCellsWithTheirAverage() {
        let cells = CityMapHeat.cells([(at: CGPoint(x: 1, y: 1), value: 0.2), (at: CGPoint(x: 3, y: 1), value: 0.6), (at: CGPoint(x: 900, y: 900), value: 1)])
        XCTAssertEqual(cells.count, 2)
        XCTAssertEqual(cells.map(\.value).min() ?? 0, 0.4, accuracy: 0.0001)
    }

    func testTheMapIsDrawnInDaylightAtNightAndInWinter() {
        for (hour, month) in [(23, 1), (3, 12), (20, 2), (12, 7)] {
            XCTAssertEqual(CityMapLight.at(hour: hour, month: month), CityMapLight(), "hour \(hour) month \(month)")
        }
        XCTAssertFalse(CityMapLight().evening)
        XCTAssertFalse(CityMapLight().winter)
    }
}
