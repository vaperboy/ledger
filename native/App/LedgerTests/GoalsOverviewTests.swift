import XCTest
@testable import Ledger

final class GoalsOverviewTests: XCTestCase {
    private func line(_ id: String, done: Bool) -> GoalLineSummary {
        GoalLineSummary(id: id, title: id, detail: "", done: done, current: false, link: "", claim: nil, reward: "")
    }

    func testFirstStepsCountOnlyTheFinishedOnes() {
        let count: GoalsCount = GoalsSummary.finished([line("a", done: true), line("b", done: false), line("c", done: true)])
        XCTAssertEqual(count, GoalsCount(done: 2, total: 3))
        XCTAssertEqual(count.text, "2 of 3")
    }

    func testNothingYetReadsAsZero() {
        XCTAssertEqual(GoalsSummary.finished([]).text, "0 of 0")
        XCTAssertEqual(GoalsSummary.claimed([]).text, "0 of 0")
    }
}
