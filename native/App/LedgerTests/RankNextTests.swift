import XCTest
@testable import Ledger

final class RankNextTests: XCTestCase {
    private func row(_ rank: Int, _ value: Double, you: Bool = false, shows: Bool = true) -> RankRowLine {
        let name: String = you ? "me" : "p\(rank)"
        return RankRowLine(id: name, rank: rank, name: name, value: value, valueText: "", isYou: you, avatar: .name(name, isYou: you), showsFigure: shows)
    }

    private func next(_ you: RankRowLine?, _ rows: [RankRowLine]) -> RankNext? {
        RankNext.make(you: you, rows: rows) { (gap: Double) -> String in "\(Int(gap))" }
    }

    func testTheNearestPlayerAheadIsTheNextPlace() {
        let me: RankRowLine = row(4, 50, you: true)
        let found: RankNext? = next(me, [row(1, 900), row(3, 200), row(2, 400), me, row(5, 10)])
        XCTAssertEqual(found?.rank, 3)
        XCTAssertEqual(found?.line, "150 to pass p3")
        XCTAssertEqual(found?.fraction, 0.25)
    }

    func testFirstPlaceAndNoBoardHaveNoNextPlace() {
        XCTAssertNil(next(row(1, 10, you: true), [row(2, 5)]))
        XCTAssertNil(next(nil, [row(1, 10)]))
    }

    func testAHiddenFigureIsNotGivenAwayByTheGap() {
        let found: RankNext? = next(row(2, 50, you: true), [row(1, 90, shows: false)])
        XCTAssertNil(found?.gapText)
        XCTAssertNil(found?.fraction)
        XCTAssertEqual(found?.line, "p1 is next ahead of you")
    }

    func testALossShowsTheGapWithoutABar() {
        let found: RankNext? = next(row(2, -20, you: true), [row(1, 30)])
        XCTAssertEqual(found?.line, "50 to pass p1")
        XCTAssertNil(found?.fraction)
    }

    func testEqualFiguresReadAsLevel() {
        XCTAssertEqual(next(row(2, 30, you: true), [row(1, 30)])?.line, "Level with p1")
    }
}
