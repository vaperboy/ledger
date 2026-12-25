import XCTest
@testable import Ledger

@MainActor
final class PeoplePagesBuildTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testThePersonPageSaysWhatIsWrong() {
        XCTAssertEqual(WorkerProfileSummary.headline(first: "H\u{00E5}kon", leaving: false, topic: nil, underpaid: true, problem: false, mood: "Unhappy"), "H\u{00E5}kon wants more pay")
        XCTAssertEqual(WorkerProfileSummary.headline(first: "H\u{00E5}kon", leaving: false, topic: nil, underpaid: false, problem: false, mood: "Happy"), "H\u{00E5}kon is doing fine")
        XCTAssertEqual(WorkerProfileSummary.line(role: "Tutor", weeks: 0, underpaid: true, duty: nil), "Tutor, new this week. Top tutors earn more.")
    }

    func testHeAndSheFollowTheFace() {
        XCTAssertEqual(WorkerProfileSummary.thinking("Unhappy", underpaid: true, .she), "She thinks she is worth more")
        XCTAssertEqual(HireOfferPage.rule(.he), "Pay what he asks or more, and he says yes. Pay less, and he may bargain or say no.")
    }

    func testLettingGoNamesTheClaimOnlyWhereTheCountryAllowsIt() {
        let with: String = WorkerProfileSummary.letGoLine(cost: "25", after: 26, range: "1 to 2", documented: false, .he)
        XCTAssertTrue(with.contains("After 26 weeks"))
        XCTAssertEqual(WorkerProfileSummary.letGoLine(cost: "25", after: nil, range: "1 to 2", documented: false, .he), "Costs 25.")
    }

    func testEveryExtraDutyShowsItsFigure() {
        XCTAssertFalse(WorkerProfileSummary.dutyValue("marketer").isEmpty)
        XCTAssertFalse(WorkerProfileSummary.dutyValue("guard").isEmpty)
        XCTAssertTrue(WorkerProfileSummary.dutyValue(nil).isEmpty)
    }

    func testTheHirePageSaysGoodsAreOrderedOnlyWithAManager() throws {
        XCTAssertTrue(try source("Features/Staff/ManagerPage.swift").contains("Goods are ordered by themselves only when you have a manager."))
    }

    func testABehindManagerGetsButtonsToHelpOnTheMainPage() throws {
        let page: String = try source("Features/Staff/ManagerPage.swift")
        let manage = try XCTUnwrap(page.range(of: "private func manage("))
        let report = try XCTUnwrap(page.range(of: "private var reportPage"))
        XCTAssertTrue(page[manage.lowerBound..<report.lowerBound].contains("helpBlock(s, desk)"))
        XCTAssertTrue(page.contains("manager-time-given"))
    }

    func testMeetingAndReportAndTheVoteHaveARow() throws {
        let page: String = try source("Features/Staff/ManagerPage.swift")
        for id in ["manager-meet", "manager-report", "manager-dismiss", "manager-did", "manager-free", "manager-pay-talk"] {
            XCTAssertTrue(page.contains("\"\(id)\""), id)
        }
        XCTAssertTrue(page.contains("Put it to the vote"))
    }

    func testTheBudgetStepperShowsTheMoneyOfTheCountry() {
        XCTAssertEqual(ManagerPage.shown(30_881, rate: 13.54), 30_881 / 13.54, accuracy: 0.001)
        XCTAssertEqual(ManagerPage.shown(100, rate: 0), 100)
    }
}
