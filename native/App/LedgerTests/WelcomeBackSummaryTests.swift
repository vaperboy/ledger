import XCTest
import GameCore
import Events
import Simulation
@testable import Ledger

@MainActor
final class WelcomeBackSummaryTests: XCTestCase {
    private func item(_ id: String, _ kind: AwayItem.Kind, amount: Double? = nil, needsYou: Bool = false) -> AwayItem {
        AwayItem(id: id, kind: kind, text: id, amount: amount, needsYou: needsYou, link: nil)
    }

    private func engine() throws -> (GameEngine, Int) {
        var e = try GameEngine.showcase(wealthy: false)
        e.markSeen()
        return (e, try XCTUnwrap(e.lastSeenDay))
    }

    private func make(_ e: GameEngine, _ seen: Int, _ online: [AwayItem]) -> WelcomeBackSummary? {
        WelcomeBackSummary.make(e, lastSeenDay: seen, awaySeconds: 9 * 3_600, online: online)
    }

    func testMoneyLinesKeepTheirAmounts() throws {
        let (e, seen) = try engine()
        let s = try XCTUnwrap(make(e, seen, [item("a", .sale, amount: 100), item("b", .auction, amount: 50)]))
        XCTAssertEqual(s.lines.map(\.amount), [100, 50])
        XCTAssertEqual(s.away, "9 hours")
    }

    func testNoCardWhenNothingHappened() throws {
        let (e, seen) = try engine()
        XCTAssertNil(make(e, seen, []))
    }

    func testThreeLinesAtMostAndTheWaitingLineStays() throws {
        let (e, seen) = try engine()
        let offer = AwayItem(id: "o", kind: .offer, text: "o", amount: nil, needsYou: true, link: .app(.inbox))
        let sales = (0..<5).map { item("s\($0)", .sale, amount: 1) }
        let s = try XCTUnwrap(make(e, seen, sales + [offer]))
        XCTAssertEqual(s.lines.count, WelcomeBackSummary.lineLimit)
        XCTAssertEqual(s.lines.last?.id, "o")
        XCTAssertEqual(s.lines.last?.link, .app(.inbox))
    }

    func testSeveralWaitingThingsBecomeOneLine() throws {
        let (e, seen) = try engine()
        let s = try XCTUnwrap(make(e, seen, [item("a", .offer, needsYou: true), item("b", .message, needsYou: true)]))
        XCTAssertEqual(s.lines.map(\.text), ["1 offer and 1 message are waiting"])
    }

    func testNotesFromReturnRecap() throws {
        var (e, seen) = try engine()
        let id: Int = try XCTUnwrap(e.state.companies.first?.id)
        e.update { s, _, _ in
            let opts = [JSONValue.option("A", "", effects: [:]), JSONValue.option("B", "", effects: [:])]
            let mid = s.addMessage(kind: "decision", from: "Test", title: "t", body: "", companyID: id, status: "open", options: opts, expiresWeek: s.week + 1)
            if let k = s.messages.firstIndex(where: { $0.id == mid }) { s.messages[k].set("status", "done"); s.messages[k].set("auto", 1); s.messages[k].set("pick", 0) }
            s.week += 2
        }
        let s = try XCTUnwrap(make(e, seen, []))
        XCTAssertTrue(s.lines.map(\.text).contains("One decision ran out and took the default answer."))
    }
}
