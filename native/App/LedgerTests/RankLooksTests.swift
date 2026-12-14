import XCTest
@testable import Ledger

final class RankLooksTests: XCTestCase {
    private func row(_ id: String, you: Bool = false) -> RankRowLine {
        RankRowLine(id: id, rank: 1, name: id, value: 0, valueText: "", isYou: you, avatar: .name(id, isYou: you), showsFigure: true)
    }

    func testEveryBoardPlayerWithoutAKnownLookIsFetchedOnce() {
        let rows: [RankRowLine] = [row("a"), row("b"), row("a"), row("me", you: true)]
        XCTAssertEqual(RankLooks.missing(rows: rows, known: [:]), ["a", "b"])
    }

    func testComputerPlayersAreNeverLookedUpOnTheServer() {
        let rows: [RankRowLine] = [row("cp-NO-1"), row("b")]
        XCTAssertEqual(RankLooks.missing(rows: rows, known: [:]), ["b"])
        XCTAssertTrue(RankLooks.isComputer("cp-NO-1"))
        XCTAssertFalse(RankLooks.isComputer("3f2a"))
    }
}
