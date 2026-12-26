import XCTest
@testable import Businesses
@testable import Ledger

@MainActor
final class PeoplePagesBuildTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testThePersonPageSaysWhatIsWrong() {
        XCTAssertEqual(WorkerProfileSummary.requestTitle("H\u{00E5}kon"), "H\u{00E5}kon would like more pay")
        XCTAssertEqual(WorkerProfileSummary.moodLabel("Unhappy", wantsPay: true), "Wants more pay")
        XCTAssertEqual(WorkerProfileSummary.moodLabel("Happy", wantsPay: false), "Happy")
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
        for (id, duty) in RoleEffects.table where id != "advisor" {
            XCTAssertNotNil(duty.effect.rangeOfCharacter(from: .decimalDigits), id)
        }
    }

    func testHowSomeoneIsDoingLeadsToOneButton() {
        XCTAssertEqual(WorkerProfileSummary.move(leaving: true, problem: true, below: true, waits: false, hasCourses: true), .raise)
        XCTAssertEqual(WorkerProfileSummary.move(leaving: false, problem: true, below: false, waits: true, hasCourses: false), .talkProblem)
        XCTAssertEqual(WorkerProfileSummary.move(leaving: false, problem: false, below: true, waits: false, hasCourses: true), .course)
        XCTAssertEqual(WorkerProfileSummary.move(leaving: false, problem: false, below: false, waits: false, hasCourses: true), .talk)
        XCTAssertEqual(WorkerProfileSummary.doingTitle(first: "Nadia", weeksLeft: 3, waits: false, mood: "Leaving", verdict: .better, .she), "Nadia leaves in 3 weeks")
        XCTAssertEqual(WorkerProfileSummary.doingTitle(first: "Nadia", weeksLeft: 0, waits: true, mood: "Mixed", verdict: .better, .she), "She does well, but waits for a raise")
    }

    func testTheCourseResultSaysWhatHappened() {
        var news = CourseNews(course: "Barista", result: "Great result", poached: true, first: "Nadia", face: nil, role: "Barista", company: "Nilsen", pronoun: .she)
        XCTAssertEqual(news.title, "A competitor hired Nadia")
        news.poached = false
        XCTAssertEqual(news.title, "Nadia got better")
        news.result = "Nothing sticks. Wasted money"
        XCTAssertEqual(news.title, "Nadia learned nothing new")
    }

    func testTheFullReportLeadsWithTheVerdict() {
        XCTAssertEqual(PersonReportBody.title(tier: 1, skill: "Strong", .she), "She could grow into a bigger job")
        XCTAssertEqual(PersonReportBody.title(tier: nil, skill: "Strong", .she), "She is strong at her work")
        XCTAssertEqual(PersonReportBody.money(-12, "12"), "Lost 12")
    }

    func testTheHirePageSaysGoodsAreOrderedOnlyWithAManager() throws {
        XCTAssertTrue(try source("Features/Staff/ManagerPage.swift").contains("Goods are ordered by themselves only when you have a manager."))
    }

    func testABehindManagerGetsButtonsToHelpInTalk() throws {
        let page: String = try source("Features/Staff/ManagerPage.swift")
        let talk = try XCTUnwrap(page.range(of: "private func talkPage("))
        let did = try XCTUnwrap(page.range(of: "private func did("))
        XCTAssertTrue(page[talk.lowerBound..<did.lowerBound].contains("helpBlock(s, desk)"))
        XCTAssertTrue(page[talk.lowerBound..<did.lowerBound].contains("\"manager-meet\""))
        XCTAssertTrue(page.contains("manager-time-given"))
        XCTAssertEqual(ManagerPage.title("Piotr", onTrack: false), "Piotr is behind target")
        XCTAssertEqual(ManagerPage.questionLine(0), "No question for you to answer today.")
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

@MainActor
final class PeopleOneWayInTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testTheCompanyPageHoldsWhatOnlyTheGroupPageHad() throws {
        let page: String = try source("Features/Staff/ManagerPage.swift")
        for id in ["manager-assistant", "manager-works-here", "management-delegation"] {
            XCTAssertTrue(page.contains("\"\(id)\""), id)
        }
    }

    func testTheAuthorityIsSetInOnePlaceAtATime() throws {
        XCTAssertTrue(try source("Features/Staff/ManagerPage.swift").contains("manager-authority-in-group"))
        XCTAssertTrue(try source("Features/Group/GroupEntityPage.swift").contains("ManagerAuthorityBlock(companyID: entity.companyID)"))
    }
}
