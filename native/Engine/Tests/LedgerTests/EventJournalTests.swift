import XCTest
@testable import Simulation
import GameCore
import Finance

final class EventJournalTests: XCTestCase {
    func testReportRouteMessageIsJournalledNotInboxed() throws {
        var e = try GameEngine.showcase(days: 45)
        _ = e.takeJournal()
        let before = e.state.messages.count
        e.update { s, _, _ in _ = s.addMessage(from: "Market", title: "Rival opens next to Test", body: "b") }
        XCTAssertEqual(e.state.messages.count, before + 1)
        XCTAssertTrue(e.state.inboxMessages.filter { $0.title == "Rival opens next to Test" }.isEmpty)
        XCTAssertEqual(e.state.newsMessages.filter { $0.title == "Rival opens next to Test" }.count, 1)
        let j = e.takeJournal()
        XCTAssertEqual(j.count, 1)
        XCTAssertEqual(j.first?.kind, .message)
        XCTAssertEqual(j.first?.route, .report)
        XCTAssertEqual(j.first?.from, "Market")
    }

    func testInboxMessageIsJournalledWithItsID() throws {
        var e = try GameEngine.showcase(days: 45)
        _ = e.takeJournal()
        var id = 0
        e.update { s, _, _ in id = s.addMessage(from: "Bank", title: "Loan back on track at X", body: "", tone: "good") }
        let j = e.takeJournal()
        XCTAssertEqual(j.count, 1)
        XCTAssertEqual(j.first?.messageID, id)
        XCTAssertEqual(j.first?.route, .inbox)
    }

    func testNoteIsJournalledOnceAWeek() throws {
        var e = try GameEngine.showcase(days: 45)
        _ = e.takeJournal()
        e.update { s, _, _ in
            s.note("Same line", tone: "bad")
            s.note("Same line", tone: "bad")
        }
        XCTAssertEqual(e.takeJournal().count, 1)
    }

    func testDropIsNotJournalled() throws {
        var e = try GameEngine.showcase(days: 45)
        _ = e.takeJournal()
        e.update { s, _, _ in _ = s.addMessage(from: "Trophy wall", title: "T", body: "") }
        XCTAssertTrue(e.takeJournal().isEmpty)
    }

    func testTakeClears() throws {
        var e = try GameEngine.showcase(days: 45)
        _ = e.takeJournal()
        e.update { s, _, _ in s.note("A line") }
        XCTAssertFalse(e.journalIsEmpty)
        XCTAssertEqual(e.takeJournal().count, 1)
        XCTAssertTrue(e.takeJournal().isEmpty)
        XCTAssertTrue(e.journalIsEmpty)
    }

    func testJournalReturnsEveryNewLineOnce() throws {
        var e = try GameEngine.showcase(days: 45)
        _ = e.takeJournal()
        e.update { s, _, _ in
            for i in 1...250 { s.note("Note \(i)") }
        }
        let j = e.takeJournal()
        XCTAssertEqual(j.count, 250)
        XCTAssertEqual(j.last?.title, "Note 250")
    }
}
