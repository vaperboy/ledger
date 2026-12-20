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

    func testMoneySumsOnlyMoneyItems() throws {
        let (e, seen) = try engine()
        let items = [item("a", .sale, amount: 100), item("b", .auction, amount: 50), item("c", .message, needsYou: true)]
        let s = WelcomeBackSummary.make(e, lastSeenDay: seen, online: items, offline: false)
        guard case .money(let total, _, _) = s.headline else { return XCTFail() }
        XCTAssertEqual(total, 150)
        XCTAssertEqual(s.waiting, ["1 message is waiting"])
    }

    func testQuietWhenNothing() throws {
        let (e, seen) = try engine()
        let s = WelcomeBackSummary.make(e, lastSeenDay: seen, online: [], offline: false)
        XCTAssertEqual(s.headline, .none)
        XCTAssertTrue(s.items.isEmpty)
        XCTAssertTrue(s.isQuiet || !s.notes.isEmpty)
    }

    func testOfflineDropsOnlineItems() throws {
        let (e, seen) = try engine()
        let s = WelcomeBackSummary.make(e, lastSeenDay: seen, online: [item("a", .sale, amount: 100)], offline: true)
        XCTAssertTrue(s.items.isEmpty)
        XCTAssertEqual(s.headline, .none)
        XCTAssertTrue(s.offline)
    }

    func testMottoStable() throws {
        let (e, seen) = try engine()
        let a = WelcomeBackSummary.make(e, lastSeenDay: seen, online: [], offline: false)
        let b = WelcomeBackSummary.make(e, lastSeenDay: seen, online: [], offline: false)
        XCTAssertEqual(a.motto, b.motto)
        XCTAssertEqual(WelcomeBackSummary.mottos.count, 12)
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
        let s = WelcomeBackSummary.make(e, lastSeenDay: seen, online: [], offline: false)
        XCTAssertTrue(s.notes.contains("One decision ran out and took the default answer."))
    }
}
