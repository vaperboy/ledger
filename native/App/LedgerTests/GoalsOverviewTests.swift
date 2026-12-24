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

    private func words(money: Bool, target: Double, progress: Double) -> String {
        MissionCardSummary.words(progress: progress, target: target, money: money) { (v: Double) -> String in "\u{00A3}\(Int(v * 0.74))" }
    }

    func testAGoalToSpendAnythingNeverReadsZeroOfZero() {
        XCTAssertEqual(words(money: true, target: 1, progress: 0), "Not done yet")
        XCTAssertEqual(words(money: true, target: 1000, progress: 500), "\u{00A3}370 of \u{00A3}740")
        XCTAssertEqual(words(money: false, target: 1, progress: 0), "0 of 1")
    }
}
