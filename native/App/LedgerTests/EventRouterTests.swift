import XCTest
import GameCore
import Events
import Simulation
@testable import Ledger

@MainActor
final class EventRouterTests: XCTestCase {
    private func makeStore() async -> GameStore {
        let s = GameStore()
        _ = await s.newGame(name: "Route", countryCode: "UK", story: .fresh, tradeID: "kiosk", companyName: "Albion Ltd")
        return s
    }

    private func context(_ store: GameStore, phase: MBEventPhase = .day) -> MBEventContext {
        MBEventContext(engine: store.engine!, phase: phase, netWorthBefore: 0)
    }

    private func message(title: String, from: String, body: String = "Details follow. More text.", status: String = "done", options: [String] = [], ev: String = "") -> Message {
        var m = Message(raw: [:])
        m.id = 91
        m.from = from
        m.title = title
        m.body = body
        m.status = status
        m.kind = options.isEmpty ? "info" : "decision"
        m.week = 1
        if !options.isEmpty {
            m.raw["opts"] = .array(options.map { (l: String) -> JSONValue in .object(["l": .string(l)]) })
        }
        if !ev.isEmpty { m.raw["ev"] = .string(ev) }
        return m
    }

    func testEveryRowHasASpec() {
        for row in EventRow.allCases { _ = MBEventCatalog.spec(row) }
        let expected: [(EventRow, MBEventLevel)] = [
            (.companySold, .moment), (.strike, .alarm), (.rivalOpens, .card), (.marketEvent, .toast), (.courtLost, .alarm),
            (.courtWon, .card), (.trophy, .moment), (.ladderGoal, .toast), (.stormDamage, .alarm)
        ]
        for (row, level) in expected {
            XCTAssertEqual(MBEventCatalog.spec(row).level, level, "\(row)")
        }
    }

    func testEverySampleIsComplete() {
        let samples = MBEventRouter.samples
        for s in samples {
            let e = s.make()
            XCTAssertTrue(!e.title.isEmpty || !e.text.isEmpty, "\(s.row) \(s.name)")
            if e.level == .moment { XCTAssertTrue(e.moment != nil || e.layout != nil, "\(s.row) \(s.name)") }
            if e.level == .alarm { XCTAssertNotNil(e.alarm, "\(s.row) \(s.name)") }
        }
        let covered = Set(samples.map { $0.row })
        let exempt: Set<EventRow> = [.silent, .otherNews, .moreUpdates, .alsoToday, .saveError, .daySales,
                                     .decisionCompany, .decisionPack, .decisionStrategic, .decisionMisconduct, .decisionFollowUp, .decisionFiller]
        for row in EventRow.allCases where !exempt.contains(row) {
            XCTAssertTrue(covered.contains(row), "\(row)")
        }
    }

    func testOpenQuestionIsNotPosted() async {
        let ctx = context(await makeStore())
        let open = message(title: "Hire a cleaner?", from: "Albion Ltd", status: "open", options: ["Yes", "No"])
        XCTAssertNil(MBEventRouter.event(for: .message(open), ctx))
        let fire = message(title: "Fire in the kitchen", from: "Albion Ltd", status: "open", options: ["Call them", "Wait"], ev: "p_fire_small")
        let e = MBEventRouter.event(for: .message(fire), ctx)
        XCTAssertEqual(e?.level, .alarm)
        XCTAssertEqual(e?.choices.count, 2)
    }

    func testRestoreKeepsOnlyAlarms() async {
        let ctx = context(await makeStore(), phase: .restore)
        let good = message(title: "A good day", from: "Market", body: "Sales rose.", ev: "g_boom")
        XCTAssertNil(MBEventRouter.event(for: .message(good), ctx))
        let sale = message(title: "Albion Ltd is about to be sold", from: "Creditors", body: "The creditors will sell it.")
        XCTAssertEqual(MBEventRouter.event(for: .message(sale), ctx)?.level, .alarm)
    }

    func testSoldNoteUsesTheSaleID() async throws {
        let store = await makeStore()
        var engine = try XCTUnwrap(store.engine)
        let first = try XCTUnwrap(engine.state.companies.first)
        let id = first.id
        let name = first.name
        engine.update { (s: inout GameState, _, _) -> Void in s.companies[0].status = .sold }
        let ctx = MBEventContext(engine: engine, phase: .day, netWorthBefore: 0)
        let note = JournalEntry(kind: .note, messageID: 0, from: "", title: "Sold \(name) for £1,000 to Buyer.", body: "", tone: "good", companyID: id, route: .report, week: engine.state.week)
        XCTAssertEqual(MBEventRouter.event(for: .journal(note), ctx)?.id, "sold-\(id)-\(engine.state.week)")
    }

    func testPlayedWeeksOfJournalRoute() throws {
        var e = try GameEngine.showcase(days: 7)
        _ = e.takeJournal()
        var journalled = 0
        var routed = 0
        for _ in 0..<56 where routed == 0 {
            let r = DayCompute.run(e, paysDrops: true)
            e = r.engine
            let journal = e.takeJournal()
            let ctx = MBEventContext(engine: e, phase: .day, netWorthBefore: 0)
            journalled += journal.count
            routed += MBEventRouter.events(journal, ctx).count
        }
        XCTAssertGreaterThan(journalled, 0)
        XCTAssertGreaterThan(routed, 0)
    }
}
