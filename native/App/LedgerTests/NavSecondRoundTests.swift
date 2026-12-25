import XCTest
@testable import Ledger

@MainActor
final class NavSecondRoundTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testEveryTapOnTheOpenTabCountsAsAReturnToItsFirstPage() {
        let store = GameStore()
        store.tab = .build
        let before: Int = store.retap(.build)
        store.setPath([.rentPlaces], for: .build)
        store.selectTab(.build)
        XCTAssertEqual(store.retap(.build), before + 1)
        store.selectTab(.build)
        XCTAssertEqual(store.retap(.build), before + 2)
        store.selectTab(.company)
        XCTAssertEqual(store.retap(.company), 0)
    }

    func testEveryLocalPageOfTheMapClosesWhenItsTabIsTappedAgain() throws {
        let pages: [(String, String)] = [
            ("Features/Build/CityMapView.swift", "roadPage = nil"),
            ("Features/Build/NewPlayerHeadStart.swift", "opened = false"),
            ("Features/Build/LandmarkPages.swift", "page = nil"),
            ("Features/Homes/HouseScreen.swift", "garageShown = false"),
            ("Features/Build/CityPlacePanel.swift", "renovating = nil"),
        ]
        for (path, reset) in pages {
            XCTAssertTrue(try source(path).contains(".closesOnRetap(of: .build) { \(reset) }"), path)
        }
    }
}
