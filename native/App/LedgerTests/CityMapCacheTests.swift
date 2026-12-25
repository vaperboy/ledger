import XCTest
import GameCore
import Simulation
import UIKit
import SwiftUI
@testable import Ledger

private struct Held: ScreenSummary {
    var value: Int
}

@MainActor
final class CityMapCacheTests: XCTestCase {
    private let london = CityKey(countryCode: "UK", cityID: "london")

    func testTheSavedViewIsKeyedByTheCityAndTheCityDataVersion() {
        XCTAssertNotEqual(CityMapLastView.name(london, version: "v1.b1"), CityMapLastView.name(london, version: "v2.b1"))
        XCTAssertNotEqual(CityMapLastView.name(london, version: "v1.b1"), CityMapLastView.name(london, version: "v1.b2"))
        XCTAssertNotEqual(CityMapLastView.name(london), CityMapLastView.name(CityKey(countryCode: "UK", cityID: "leeds")))
        XCTAssertEqual(CityMapLastView.name(london), CityMapLastView.name(london))
    }

    func testASavedViewComesBack() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        XCTAssertNil(CityMapLastView.load(london, in: folder))
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) }
        CityMapLastView.save(image, key: london, in: folder)
        XCTAssertNotNil(CityMapLastView.load(london, in: folder))
    }

    func testTheOverviewIsNeverLargerThanItsLimit() {
        XCTAssertEqual(CityMapOverview.scale(for: CGSize(width: 800, height: 900)), 1)
        XCTAssertEqual(CityMapOverview.scale(for: CGSize(width: 3200, height: 8000)), CityMapOverview.longest / 8000)
    }

    func testAReloadNeverClearsWhatIsShown() async throws {
        let s = GameStore()
        _ = await s.newGame(name: "Shown", countryCode: "UK")
        let first: Held? = await s.readySummary("shown", stamp: "a") { (_: GameEngine) in Held(value: 1) }
        XCTAssertEqual(first?.value, 1)
        for stamp in ["b", "c", "d"] {
            let during: Held? = s.laterSummary("shown", stamp: stamp) { (_: GameEngine) in Held(value: 2) }
            XCTAssertNotNil(during)
        }
        let deadline = Date().addingTimeInterval(5)
        var now: Held? = s.laterSummary("shown", stamp: "d") { (_: GameEngine) in Held(value: 2) }
        while now?.value != 2 && Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
            now = s.laterSummary("shown", stamp: "d") { (_: GameEngine) in Held(value: 2) }
            XCTAssertNotNil(now)
        }
        XCTAssertEqual(now?.value, 2)
    }
}

@MainActor
final class PlaceArtSizeTests: XCTestCase {
    func testARowPictureIsBakedForTheRowAndNotForTheBuilding() {
        XCTAssertEqual(PlaceArtLayer<EmptyView>.pixels(width: 600, height: 600, box: CGSize(width: 44, height: 44), scale: 3), 132)
        XCTAssertEqual(PlaceArtLayer<EmptyView>.pixels(width: 100, height: 100, box: CGSize(width: 180, height: 180), scale: 3), 200)
    }
}
