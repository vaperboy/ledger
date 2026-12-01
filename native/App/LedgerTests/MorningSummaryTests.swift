import XCTest
@testable import Ledger

@MainActor
final class MorningSummaryTests: XCTestCase {
    private func makeStore() -> GameStore {
        let s = GameStore()
        s.newGame(name: "Morning", countryCode: "UK")
        return s
    }

    func testWeekCloseHasNoMorning() {
        let store = makeStore()
        var e: GameEngine = store.engine!
        for _ in 0..<6 {
            let r = DayCompute.run(e, today: 1, mark: nil)
            e = r.engine
        }
        let seventh = DayCompute.run(e, today: 1, mark: nil)
        XCTAssertNil(MorningSummary.make(seventh))
    }

    func testLinesCapAtThree() {
        let store = makeStore()
        let r = DayCompute.run(store.engine!, today: 1, mark: nil)
        let summary = MorningSummary.make(r)
        XCTAssertNotNil(summary)
        let more = summary!.adding(lines: ["One", "Two", "Three", "Four", "One"])
        XCTAssertEqual(more.lines.count, 3)
        XCTAssertEqual(Set(more.lines).count, 3)
    }

    func testQuietDayShowsTwoTiles() {
        let store = makeStore()
        var e: GameEngine = store.engine!
        e.update { (s: inout GameState, _, _) -> Void in s.companies = [] }
        let r = DayCompute.run(e, today: 1, mark: nil)
        let summary = MorningSummary.make(r)
        XCTAssertEqual(summary?.isQuiet, true)
    }
}
