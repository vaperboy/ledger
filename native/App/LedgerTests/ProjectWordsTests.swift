import XCTest
@testable import Ledger

final class ProjectWordsTests: XCTestCase {
    func testHeadlinesSayWhatMatters() {
        XCTAssertEqual(ProjectWords.jobsHeadline(count: 2, late: 1, isEvent: false), "2 jobs, 1 late")
        XCTAssertEqual(ProjectWords.jobsHeadline(count: 1, late: 0, isEvent: true), "1 booking, all on time")
        XCTAssertEqual(ProjectWords.jobsHeadline(count: 0, late: 0, isEvent: false), "No job on the go")
        XCTAssertEqual(ProjectWords.developmentsHeadline(count: 2, held: 1), "2 developments, 1 held up")
        XCTAssertEqual(ProjectWords.bidsHeadline(open: 0, waiting: 2), "2 bids waiting")
        XCTAssertEqual(ProjectWords.finishedHeadline(count: 0, isDeveloper: false, isEvent: false), "Nothing finished yet")
    }

    func testStatusAndWeeksWords() {
        XCTAssertEqual(ProjectWords.jobStatus(overdue: 2, held: true, started: true, dated: true, isEvent: false), "Late 2 wk")
        XCTAssertEqual(ProjectWords.jobStatus(overdue: 0, held: false, started: false, dated: true, isEvent: false), "Waiting its turn")
        XCTAssertEqual(ProjectWords.weeks(7...11), "7–11 weeks")
        XCTAssertEqual(ProjectWords.weeks(2...2), "2 weeks")
        XCTAssertEqual(ProjectWords.stage("build", weeksLeft: 4, held: true), "Building · 4 wk left · held up")
    }
}
