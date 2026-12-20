import XCTest
import GameCore
import Events
import Simulation
@testable import Ledger

@MainActor
final class DecisionCardSummaryTests: XCTestCase {
    private func message(from: String = "Maria Lopez, shop manager", week: Int = 10, expires: Int? = 12) -> Message {
        var m = Message(raw: [:])
        m.id = 7
        m.from = from
        m.title = "Repair the freezer?"
        m.body = "It broke down."
        m.week = week
        m.expiresWeek = expires
        m.status = "open"
        m.kind = "decision"
        m.raw["opts"] = .array(["Yes", "No"].map { (l: String) -> JSONValue in .object(["l": .string(l)]) })
        return m
    }

    func testNoLeftYesRight() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let m = message()
        e.update { (s: inout GameState, _, _) -> Void in s.messages.append(m) }
        let options = MBTalkRouter.decisionOptions(for: m, in: e)
        XCTAssertEqual(options.map { $0.title }, ["No", "Yes"])
        XCTAssertEqual(options.map { $0.role }, [.refusal, .positive])
    }

    func testCardCarriesEveryAnswerAndOneWaitingCount() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let m = message()
        e.update { (s: inout GameState, _, _) -> Void in s.messages.append(m) }
        let s = DecisionCardSummary.make(m, in: e)
        XCTAssertEqual(Set(s.options.map { $0.title }), ["Yes", "No"])
        XCTAssertEqual(s.waiting, e.pendingDecisionCount)
    }

    func testTheDayMoveCardShowsItsMovesWithNumbers() throws {
        var e = try GameEngine.showcase(wealthy: false)
        e.ensureDayCard()
        let card = try XCTUnwrap(e.dayCard)
        let s = DecisionCardSummary.make(card, in: e)
        XCTAssertGreaterThanOrEqual(s.options.count, 2)
        XCTAssertTrue(s.options.allSatisfy { $0.effect.hasPrefix("About ") && !$0.holds })
    }

    func testManagerBringsEveryDecision() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let s = DecisionCardSummary.make(message(), in: e)
        XCTAssertEqual(s.sender, MBManager.name)
        XCTAssertEqual(s.role, MBManager.role)
    }

    func testMoodFollowsTone() {
        var m = message()
        XCTAssertEqual(m.managerMood, .happy)
        m.tone = "bad"
        XCTAssertEqual(m.managerMood, .worried)
        m.tone = "good"
        XCTAssertEqual(m.managerMood, .celebrating)
        m.isAlert = true
        XCTAssertEqual(m.managerMood, .worried)
    }

    func testDayMood() {
        XCTAssertEqual(MBManagerMood.forDay(net: -5, average: 10, cashLow: false, bestDay: false), .worried)
        XCTAssertEqual(MBManagerMood.forDay(net: 50, average: 10, cashLow: true, bestDay: true), .worried)
        XCTAssertEqual(MBManagerMood.forDay(net: 50, average: 10, cashLow: false, bestDay: false), .celebrating)
        XCTAssertEqual(MBManagerMood.forDay(net: 10, average: 10, cashLow: false, bestDay: true), .celebrating)
        XCTAssertEqual(MBManagerMood.forDay(net: 10, average: 10, cashLow: false, bestDay: false), .happy)
    }

    func testCompanyNamedOnce() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let company = try XCTUnwrap(e.state.companies.first)
        var m = message(from: "Ava Brown, \(company.name)")
        m.companyID = company.id
        m.title = "Cut prices at the shop from \(company.name)?"
        let s = DecisionCardSummary.make(m, in: e)
        XCTAssertEqual(s.sender, MBManager.name)
        XCTAssertEqual(s.role, company.name)
        XCTAssertFalse(s.question.contains("from \(company.name)"))
    }

    func testChatAnswerAppliesOnce() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let m = message()
        e.update { (s: inout GameState, _, _) -> Void in s.messages.append(m) }
        XCTAssertTrue(e.answerDecision(messageID: m.id, option: 0).applied)
        XCTAssertFalse(e.answerDecision(messageID: m.id, option: 0).applied)
    }

    func testPopupItemKnowsItsMessage() {
        XCTAssertEqual(DecisionPopupItem.message(7).messageID, 7)
        XCTAssertNil(DecisionPopupItem.offer.messageID)
    }

    func testOpenDecisionHasNoInboxButtonsOfItsOwn() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let m = message()
        e.update { (s: inout GameState, _, _) -> Void in s.messages.append(m) }
        let row = InboxRowSummary.make(m, in: e, pinned: false)
        XCTAssertTrue(row.isDecision)
        XCTAssertTrue(row.answers.isEmpty)
        XCTAssertEqual(DecisionCardSummary.make(m, in: e).options.count, 2)
    }
}
