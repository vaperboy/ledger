import XCTest
import GameCore
import Events
import Simulation
@testable import Ledger

@MainActor
final class InboxSummaryTests: XCTestCase {
    private func question(id: Int, expires: Int? = nil) -> Message {
        var m = Message(raw: [:])
        m.id = id
        m.from = "Maria Lopez, shop manager"
        m.title = "Repair the freezer?"
        m.body = "It broke down."
        m.status = "open"
        m.kind = "decision"
        m.expiresWeek = expires
        m.raw["opts"] = .array(["Yes", "No"].map { (l: String) -> JSONValue in .object(["l": .string(l)]) })
        return m
    }

    private func summary(_ e: GameEngine, filter: InboxFilter = .all, pinned: Set<Int> = []) -> InboxSummary {
        InboxSummary.make(e, filter: filter, query: "", companyFilter: nil, limit: 40, pinned: pinned)
    }

    func testDecisionRowNamesItsSender() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let messages: [Message] = [question(id: 901)]
        e.update { s, _, _ in s.messages = messages }
        let row = try XCTUnwrap(summary(e).sections.flatMap { $0.rows }.first { $0.id == 901 })
        XCTAssertEqual(row.sender, "Maria Lopez, shop manager")
        XCTAssertNil(row.crest)
    }

    func testBusinessMessageNamesItsSender() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let company = try XCTUnwrap(e.state.companies.first)
        var note = question(id: 904)
        note.from = "Ava Brown, \(company.name)"
        note.companyID = company.id
        note.status = "done"
        note.kind = "info"
        note.raw["opts"] = .array([])
        note.isAlert = true
        let messages: [Message] = [note]
        e.update { s, _, _ in s.messages = messages }
        let row = try XCTUnwrap(summary(e).sections.flatMap { $0.rows }.first { $0.id == 904 })
        XCTAssertEqual(row.sender, "Ava Brown, \(company.name)")
        XCTAssertTrue(row.answers.isEmpty)
    }

    func testOpenManagerDecisionIsShownOnTheDecisionCard() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let messages: [Message] = [question(id: 901)]
        e.update { s, _, _ in s.messages = messages }
        let row = try XCTUnwrap(summary(e).sections.flatMap { $0.rows }.first { $0.id == 901 })
        XCTAssertTrue(row.isDecision)
        XCTAssertTrue(row.isOpen)
        XCTAssertFalse(row.isDue)
        XCTAssertTrue(row.answers.isEmpty)
    }

    func testPinnedRowsLeaveTheirSection() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let messages: [Message] = [question(id: 901), question(id: 902)]
        e.update { s, _, _ in s.messages = messages }
        XCTAssertTrue(summary(e).pinned.isEmpty)
        let pinned = summary(e, pinned: [902])
        XCTAssertEqual(pinned.pinned.map { $0.id }, [902])
        XCTAssertFalse(pinned.sections.flatMap { $0.rows }.contains { $0.id == 902 })
        XCTAssertTrue(pinned.sections.flatMap { $0.rows }.contains { $0.id == 901 })
    }

    func testAPinnedQuestionStaysOnTopAndOtherPinsGoBelow() throws {
        var e = try GameEngine.showcase(wealthy: false)
        var handled = question(id: 902)
        handled.status = "done"
        let messages: [Message] = [question(id: 901), handled]
        e.update { s, _, _ in s.messages = messages }
        let s = summary(e, pinned: [901, 902])
        XCTAssertEqual(s.pinnedAsking.map { $0.id }, [901])
        XCTAssertEqual(s.pinnedOther.map { $0.id }, [902])
    }

    func testNothingUnansweredSitsBelowPinnedMessages() throws {
        var e = try GameEngine.showcase(wealthy: false)
        var plain = question(id: 903)
        plain.kind = "info"
        plain.raw["opts"] = .array([])
        var done = question(id: 904)
        done.status = "done"
        let messages: [Message] = [question(id: 901), question(id: 902), plain, done]
        e.update { s, _, _ in s.messages = messages }
        for filter in InboxFilter.allCases {
            for pinned: Set<Int> in [[], [901], [903, 904], [901, 902, 903, 904]] {
                let s = summary(e, filter: filter, pinned: pinned)
                let below = s.pinnedOther + s.otherSections.flatMap { $0.rows }
                XCTAssertTrue(below.allSatisfy { !$0.isOpen }, "\(filter.rawValue) pinned \(pinned.sorted())")
            }
        }
    }

    func testHeaderAndHeroAgree() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let messages: [Message] = [question(id: 901)]
        e.update { s, _, _ in s.messages = messages }
        let s = summary(e)
        XCTAssertEqual(s.waiting, e.pendingDecisionCount)
        XCTAssertEqual(s.payroll.count, e.payrollAlerts().count)
    }

    func testCategoryComputedOnce() throws {
        var e = try GameEngine.showcase(wealthy: false)
        var loan = question(id: 903)
        loan.title = "A loan payment is due"
        let messages: [Message] = [question(id: 901), loan]
        e.update { s, _, _ in s.messages = messages }
        let rows = summary(e).sections.flatMap { $0.rows }
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.first { $0.id == 903 }?.glyph, .bank)
        XCTAssertEqual(rows.first { $0.id == 901 }?.glyph, .newspaper)
    }

    func testFiltersSplitDecisionsFromHandled() throws {
        var e = try GameEngine.showcase(wealthy: false)
        var handled = question(id: 902)
        handled.status = "done"
        let messages: [Message] = [question(id: 901), handled]
        e.update { s, _, _ in s.messages = messages }
        XCTAssertEqual(summary(e, filter: .needsYou).sections.flatMap { $0.rows }.map { $0.id }, [901])
        XCTAssertEqual(summary(e, filter: .handled).sections.flatMap { $0.rows }.map { $0.id }, [902])
        XCTAssertEqual(summary(e, filter: .all).sections.flatMap { $0.rows }.count, 2)
    }

    func testKindsMatchTheMessagesAndNarrowTheList() throws {
        var e = try GameEngine.showcase(wealthy: false)
        var loan = question(id: 903)
        loan.title = "A loan payment is due"
        let messages: [Message] = [question(id: 901), loan]
        e.update { s, _, _ in s.messages = messages }
        XCTAssertEqual(summary(e).kinds, [.money, .updates])
        let money = InboxSummary.make(e, filter: .all, query: "", companyFilter: nil, limit: 40, pinned: [], kind: .money)
        XCTAssertEqual(money.sections.flatMap { $0.rows }.map { $0.id }, [903])
        XCTAssertEqual(money.kinds, [.money, .updates])
    }

    func testOverviewCountsUnreadAndTheNextDeadline() throws {
        var e = try GameEngine.showcase(wealthy: false)
        var note = question(id: 905)
        note.status = "done"
        note.kind = "doc"
        note.raw["opts"] = .array([])
        var handled = question(id: 906)
        handled.status = "done"
        handled.kind = "info"
        handled.raw["opts"] = .array([])
        XCTAssertEqual(handled.list, .news)
        let messages: [Message] = [note, handled]
        e.update { s, _, _ in s.messages = messages }
        XCTAssertEqual(summary(e).unread, 1)
        XCTAssertEqual(summary(e).waiting, e.pendingDecisionCount)
        XCTAssertEqual(InboxWords.headline(waiting: 3), "3 need your answer")
        XCTAssertEqual(InboxWords.headline(waiting: 0), "Nothing needs you")
        XCTAssertEqual(InboxWords.line(waiting: 3, dueToday: 1, unread: 1), "The first one is due today. 1 message is new.")
        XCTAssertFalse(InboxWords.line(waiting: 1, dueToday: 0, unread: 0).contains("None"))
        XCTAssertEqual(InboxWords.filtered(count: 5, filter: .all, kind: .money), "5 messages about money")
        XCTAssertEqual(InboxWords.filteredLine(company: "Nilsen Kaffe", unread: 1), "Only from Nilsen Kaffe. 1 is new.")
        XCTAssertEqual(InboxWords.everyCompany(2), "Both")
        XCTAssertEqual(InboxWords.everyCompany(3), "All")
    }
}
