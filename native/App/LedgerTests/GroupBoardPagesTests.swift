import XCTest
import GameCore
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class GroupBoardPagesTests: XCTestCase {
    private func choice(_ id: String, _ preview: String, _ group: String) -> OwnerMeetings.Choice {
        OwnerMeetings.Choice(id: id, label: id, preview: preview, group: group)
    }

    private func quarter(profit: Double, before: Double?, months: Int = 3) -> QuarterReview {
        QuarterReview(months: months, profit: profit, profitBefore: before, sales: 1_000, salesChange: nil, rating: nil)
    }

    func testAVoteNobodyElseSatInReadsAsYourOwn() {
        XCTAssertEqual(BoardAgendaSummary.detail(carried: true, yesShare: 100, voters: 0), "You said yes")
        XCTAssertEqual(BoardAgendaSummary.detail(carried: false, yesShare: 0, voters: 0), "You said no")
        XCTAssertEqual(BoardAgendaSummary.detail(carried: true, yesShare: 100, voters: 3), "All said yes")
        XCTAssertTrue(BoardAgendaSummary.detail(carried: false, yesShare: 40, voters: 3).hasPrefix("Voted down"))
    }

    func testTheNextMeetingSaysWhen() {
        XCTAssertEqual(BoardReviewSummary.when(0), "now")
        XCTAssertEqual(BoardReviewSummary.when(1), "in 1 week")
        XCTAssertEqual(BoardReviewSummary.when(9), "in 9 weeks")
        XCTAssertEqual(BoardReviewSummary.when(0, date: "1 Mar 2027"), "now")
        XCTAssertEqual(BoardReviewSummary.when(2, date: "1 Mar 2027"), "in 2 weeks \u{00B7} 1 Mar 2027")
    }

    func testTheReviewHeadlineFollowsTheQuarter() {
        XCTAssertEqual(OwnerReviewSummary.headline(quarter(profit: 200, before: 100)), "A strong quarter")
        XCTAssertEqual(OwnerReviewSummary.headline(quarter(profit: 50, before: 100)), "A weaker quarter")
        XCTAssertEqual(OwnerReviewSummary.headline(quarter(profit: -10, before: nil)), "A losing quarter")
        XCTAssertEqual(OwnerReviewSummary.headline(quarter(profit: 0, before: nil, months: 0)), "A new quarter")
    }

    func testTheReviewAsksOneThingAtATimeAndSettlesOnlyAChange() {
        var picks = ReviewPicks(choices: [choice("dir:growth", "Current. More sales.", "direction"), choice("dir:lean", "Less spent.", "direction"),
                                          choice("bud:1", "Current. Asks first.", "authority"), choice("bud:2", "Decides.", "authority")])
        XCTAssertEqual(picks.open, "direction")
        picks.pick(picks.options("direction")[0])
        XCTAssertEqual(picks.open, "authority")
        picks.pick(picks.options("authority")[0])
        XCTAssertNil(picks.open)
        XCTAssertFalse(picks.canSettle)
        picks.reset()
        picks.pick(picks.options("direction")[1])
        picks.pick(picks.options("authority")[0])
        XCTAssertTrue(picks.canSettle)
        XCTAssertEqual(picks.changes.map { $0.id }, ["dir:lean"])
    }

    func testTheBoardTableKeepsEveryoneOnScreen() {
        for count in 1...BoardRound.shown {
            for index in 0..<count {
                let p: CGPoint = BoardRound.point(index, of: count, width: 280)
                XCTAssertGreaterThanOrEqual(p.x, 46)
                XCTAssertLessThanOrEqual(p.x, 234)
            }
        }
        XCTAssertEqual(BoardRound.point(0, of: 4, width: 300).x, 150, accuracy: 0.5)
    }
}
