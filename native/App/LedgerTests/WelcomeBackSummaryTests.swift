import XCTest
import GameCore
import Events
import Simulation
import OnlineLogic
@testable import Ledger

@MainActor
final class WelcomeBackSummaryTests: XCTestCase {
    private func item(_ id: String, _ kind: AwayKind, amount: Double? = nil, needsYou: Bool = false) -> AwayEntry {
        AwayEntry(id: id, kind: kind, text: id, amount: amount, needsYou: needsYou)
    }

    private func engine() throws -> (GameEngine, Int) {
        var e = try GameEngine.showcase(wealthy: false)
        e.markSeen()
        return (e, try XCTUnwrap(e.lastSeenDay))
    }

    private func make(_ e: GameEngine, _ seen: Int, _ online: [AwayEntry]) -> WelcomeBackSummary? {
        WelcomeBackSummary.make(e, lastSeenDay: seen, awaySeconds: 9 * 3_600, online: online)
    }

    func testMoneyLinesKeepTheirAmounts() throws {
        let (e, seen) = try engine()
        let s = try XCTUnwrap(make(e, seen, [item("a", .sale, amount: 100), item("b", .auction, amount: 50)]))
        XCTAssertEqual(s.lines.map(\.amount), [100, 50])
        XCTAssertEqual(s.away, "9 hours")
        XCTAssertEqual(s.more, 0)
    }

    func testNoCardWhenNothingHappened() throws {
        let (e, seen) = try engine()
        XCTAssertNil(make(e, seen, []))
    }

    func testThreeLinesWaitingFirstAndTheRestCounted() throws {
        let (e, seen) = try engine()
        let offer = AwayEntry(id: "o", kind: .offer, text: "o", needsYou: true, destination: .marketplace)
        let sales = (0..<5).map { item("s\($0)", .sale, amount: 1) }
        let s = try XCTUnwrap(make(e, seen, sales + [offer]))
        XCTAssertEqual(s.lines.count, WelcomeBackSummary.lineLimit)
        XCTAssertEqual(s.lines.first?.destination, .marketplace)
        XCTAssertEqual(s.more, 3)
    }

    func testSampleGoesThroughTheServerMapping() async throws {
        let (e, seen) = try engine()
        let entries = try await SampleAwaySource().items(since: Date(timeIntervalSince1970: 1_000))
        let s = try XCTUnwrap(make(e, seen, entries))
        XCTAssertEqual(s.lines.map(\.text), ["Ola made an offer for your van", "Your car lift was sold"])
        XCTAssertEqual(s.lines.last?.amount, e.internalAmount(3_250, currency: "NOK"))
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
