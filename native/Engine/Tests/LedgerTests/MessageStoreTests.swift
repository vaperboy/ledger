import XCTest
import GameCore
@testable import Simulation

final class MessageStoreTests: XCTestCase {
    func newEngine() throws -> GameEngine { try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 4242) }

    func testOneEventWrittenThroughEveryEntryPointAppearsExactlyOnce() throws {
        var e = try newEngine()
        e.update { s, _, _ in
            s.addMessage(from: "Deliveries", title: "Parcel arrived", body: "b")
            s.note("Parcel arrived")
            s.news("Parcel arrived")
            s.note("Parcel arrived", tone: "good")
        }
        XCTAssertEqual(e.state.messages.filter { $0.title == "Parcel arrived" }.count, 1)
        XCTAssertEqual(e.state.newsMessages.filter { $0.title == "Parcel arrived" }.count, 1)
    }

    func testAnItemToActOnIsInTheInboxAndNotInTheNews() throws {
        var e = try newEngine()
        var id = 0
        e.update { s, _, _ in
            id = s.addMessage(kind: "ask", from: "Cafe", title: "Approve the budget", body: "b", status: "open", options: [.option("Yes"), .option("No")])
        }
        XCTAssertTrue(e.state.inboxMessages.contains { $0.id == id })
        XCTAssertFalse(e.state.newsMessages.contains { $0.id == id })
        XCTAssertFalse(e.news.contains { $0.id == id })
        XCTAssertEqual(e.state.messages.filter { $0.id == id }.count, 1)
    }

    func testAnAlertAndADocumentAreInboxItems() throws {
        var e = try newEngine()
        var alert = 0
        var doc = 0
        e.update { s, _, _ in
            alert = s.addMessage(from: "Bank", title: "Overdraft", body: "b", tone: "bad", sev: 4)
            doc = s.addMessage(kind: "doc", from: "Market research", title: "Survey ready", body: "b")
        }
        XCTAssertEqual(e.state.messages.first { $0.id == alert }?.list, .inbox)
        XCTAssertEqual(e.state.messages.first { $0.id == doc }?.list, .inbox)
    }

    func testAnInfoItemIsInTheNewsOnly() throws {
        var e = try newEngine()
        var id = 0
        e.update { s, _, _ in
            id = s.addMessage(from: "Cafe", title: "A quiet week", body: "Nothing to do.")
            s.note("A worker left the farm", tone: "bad")
            s.news("Electricity is cheaper.")
        }
        XCTAssertFalse(e.state.inboxMessages.contains { $0.id == id })
        XCTAssertTrue(e.state.newsMessages.contains { $0.id == id })
        XCTAssertTrue(e.state.inboxMessages.isEmpty)
        let mine: Set<String> = ["A quiet week", "A worker left the farm", "Electricity is cheaper."]
        XCTAssertEqual(e.news.map { $0.text }.filter { mine.contains($0) }.sorted(), mine.sorted())
    }

    func testReportsTheFeedAndTheJournalReadTheSameStore() throws {
        var e = try newEngine()
        _ = e.takeJournal()
        var id = 0
        e.update { s, _, _ in
            s.markReport(netWorth: 0)
            id = s.addMessage(from: "Deliveries", title: "Parcel arrived", body: "b")
            s.note("A big order", tone: "good")
        }
        let stored = e.state.messages.first { $0.id == id }
        XCTAssertNotNil(stored)
        XCTAssertTrue(e.state.reportLines.contains { $0.id == id })
        XCTAssertTrue(e.state.feedToday().contains { $0.id == id })
        XCTAssertTrue(Set(e.state.reportLines.map { $0.id }).isSubset(of: Set(e.state.feedToday().map { $0.id })))
        let journal = e.takeJournal()
        XCTAssertEqual(Set(journal.map { $0.messageID }), Set(e.state.reportLines.map { $0.id }))
        XCTAssertTrue(e.journalIsEmpty)
        for key in ["news", "feedD", "evj"] { XCTAssertNil(e.state.rest[key], key) }
        XCTAssertNil(e.state.rest["rep"]?["ev"].array.first)
    }

    func testWorldNewsIsNotReplayedAsAnEventButIsInTheReport() throws {
        var e = try newEngine()
        _ = e.takeJournal()
        e.update { s, _, _ in
            s.markReport(netWorth: 0)
            s.news("A new oil discovery is announced.", tone: "good")
        }
        XCTAssertTrue(e.takeJournal().isEmpty)
        XCTAssertTrue(e.state.reportLines.contains { $0.title.hasPrefix("A new oil discovery") })
    }

    func testTheSameLineWithNewFiguresUpdatesTheOneMessage() throws {
        var e = try newEngine()
        e.update { s, _, _ in
            s.news("Electricity is 5% dearer than three months ago.", tone: "bad")
            s.news("Electricity is 6% dearer than three months ago.", tone: "bad")
        }
        let lines = e.state.worldNews.filter { $0.title.hasPrefix("Electricity") }
        XCTAssertEqual(lines.count, 1)
        XCTAssertTrue(lines[0].title.contains("6%"))
    }

    func testAnEventInTwoDifferentWeeksIsTwoMessages() throws {
        var e = try newEngine()
        e.update { s, _, _ in
            s.note("Parcel arrived")
            s.week += 1
            s.note("Parcel arrived")
        }
        XCTAssertEqual(e.state.messages.filter { $0.title == "Parcel arrived" }.count, 2)
    }

    func testTheDayReportShowsAnEventOnceNotInTheMessagesAndTheLines() throws {
        var (e, _) = try (newEngine(), 0)
        let before = e
        let out = e.nextDay()
        e.update { s, _, _ in s.addMessage(from: "Deliveries", title: "Parcel arrived", body: "b") }
        let fresh: [Message] = out.newMessages + e.state.messages.filter { $0.title == "Parcel arrived" }
        let r = e.dayReport(from: before, fresh: fresh)
        let shown: [String] = r.good + r.bad + r.notes + r.messages
        XCTAssertEqual(shown.filter { $0 == "Parcel arrived" }.count, 1)
    }

    func testTrimmingKeepsTheNewestNewsAndEveryOpenDecision() throws {
        var e = try newEngine()
        var open = 0
        e.update { s, _, _ in
            open = s.addMessage(kind: "ask", from: "Cafe", title: "Decide", body: "b", status: "open", options: [.option("Yes")])
            for n in 0..<(GameState.newsKept + 40) { s.note("Line \(n)") }
            s.trimNews()
        }
        XCTAssertEqual(e.state.newsMessages.count, GameState.newsKept)
        XCTAssertTrue(e.state.messages.contains { $0.id == open })
        XCTAssertTrue(e.state.newsMessages.contains { $0.title == "Line \(GameState.newsKept + 39)" })
    }
}
