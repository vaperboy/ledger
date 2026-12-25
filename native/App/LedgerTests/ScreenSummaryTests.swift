import XCTest
import GameCore
import Simulation
@testable import Ledger

private struct SummaryProbe: ScreenSummary {
    var value: Int
}

@MainActor
final class ScreenSummaryTests: XCTestCase {
    private func makeStore() async -> GameStore {
        let s = GameStore()
        _ = await s.newGame(name: "Kept", countryCode: "UK")
        return s
    }

    func testAChangingStampReplacesTheKeptSummaryInsteadOfAddingOne() async {
        let s = await makeStore()
        let before: Int = s.keptSummaryCount
        for i in 0..<20 {
            let made: SummaryProbe? = s.summary("probe", stamp: "\(i)") { (_: GameEngine) in SummaryProbe(value: i) }
            XCTAssertEqual(made?.value, i)
        }
        XCTAssertEqual(s.keptSummaryCount, before + 1)
    }

    func testARefreshedSummaryShowsTheOldValueUntilTheNewOneIsReady() async throws {
        let s = await makeStore()
        let first: SummaryProbe? = s.refreshedSummary("late", stamp: "a") { (_: GameEngine) in SummaryProbe(value: 1) }
        XCTAssertEqual(first?.value, 1)
        let held: SummaryProbe? = s.refreshedSummary("late", stamp: "b") { (_: GameEngine) in SummaryProbe(value: 2) }
        XCTAssertEqual(held?.value, 1)
        let deadline = Date().addingTimeInterval(5)
        var now: SummaryProbe? = held
        while now?.value != 2 && Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
            now = s.refreshedSummary("late", stamp: "b") { (_: GameEngine) in SummaryProbe(value: 2) }
        }
        XCTAssertEqual(now?.value, 2)
    }
}

@MainActor
final class BuildingPictureSizeTests: XCTestCase {
    func testAThumbnailIsNotBakedAtTheSizeOfTheArt() {
        XCTAssertEqual(BuildingPicture.pixels(width: 900, height: 1200, shown: 64, scale: 3), 192)
        XCTAssertEqual(BuildingPicture.pixels(width: 1200, height: 600, shown: 64, scale: 3), 384)
        XCTAssertEqual(BuildingPicture.pixels(width: 300, height: 300, shown: 260, scale: 3), 300)
    }

    func testABuildingPictureIsNeverShownMoreThanHalfAsBigAgain() {
        XCTAssertEqual(BuildingPicture.longest(natural: 120, scale: 3), 60)
        XCTAssertEqual(BuildingPicture.longest(natural: 600, scale: 3), 300)
    }
}
