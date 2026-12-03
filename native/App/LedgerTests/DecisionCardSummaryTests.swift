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
        e.update { (s: inout GameState, _, _) -> Void in s.inbox.append(m) }
        let talk = try XCTUnwrap(MBTalkRouter.talk(for: m, in: e))
        XCTAssertEqual(talk.options.map { $0.title }, ["No", "Yes"])
        XCTAssertEqual(talk.options.map { $0.role }, [.refusal, .positive])
    }

    func testExpiryFraction() throws {
        var e = try GameEngine.showcase(wealthy: false)
        e.update { (s: inout GameState, _, _) -> Void in
            s.week = 11
            s.day = 0
        }
        let s = DecisionCardSummary.make(message(), in: e)
        XCTAssertEqual(try XCTUnwrap(s.expiry), 0.5, accuracy: 0.0001)
    }

    func testSenderSplit() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let s = DecisionCardSummary.make(message(), in: e)
        XCTAssertEqual(s.sender, "Maria Lopez")
        XCTAssertEqual(s.role, "shop manager")
    }

    func testCompanyNamedOnce() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let company = try XCTUnwrap(e.state.companies.first)
        var m = message(from: "Ava Brown, \(company.name)")
        m.companyID = company.id
        m.title = "Cut prices at the shop from \(company.name)?"
        let s = DecisionCardSummary.make(m, in: e)
        XCTAssertEqual(s.sender, "Ava Brown")
        XCTAssertEqual(s.role, company.name)
        XCTAssertNil(s.companyName)
        XCTAssertFalse(s.question.contains("from \(company.name)"))
    }

    func testChatAnswerAppliesOnce() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let m = message()
        e.update { (s: inout GameState, _, _) -> Void in s.inbox.append(m) }
        let talk = try XCTUnwrap(MBTalkRouter.talk(for: m, in: e))
        XCTAssertTrue(e.answerDecision(messageID: m.id, option: 0).applied)
        XCTAssertFalse(e.answerDecision(messageID: m.id, option: 0).applied)
        XCTAssertEqual(DecisionChatHost.unappliedStep(in: talk).messages.first?.kind, .system)
    }
}
