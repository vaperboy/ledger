import XCTest
@testable import Events
@testable import Businesses
import GameCore
import Finance
import Simulation

final class EventSystemTests: XCTestCase {
    private func openCafe() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 7)
        let id = ScenarioTests.start(&e, "cafe")
        return (e, id)
    }

    func testAnIgnoredEventAppliesItsOwnOutcomeNotTheFirstChoice() throws {
        var (e, id) = try openCafe()
        var chosen = 0, hurt = 0, quiet = 0
        e.update { s, _, _ in
            let gain: JSONValue = .option("Take the free money", "", effects: ["cash": 50_000])
            let other: JSONValue = .option("Let it go")
            chosen = s.postEvent(from: "Test", title: "An offer", body: "", companyID: id, options: [gain, other], expiresWeek: s.week + 1,
                                 event: "test_choice", ignore: .choice(1, "Left alone."))
            let cheap: JSONValue = .option("Pay a little", "", effects: ["cash": -1_000])
            hurt = s.postEvent(from: "Test", title: "A problem", body: "", companyID: id, options: [cheap, other], expiresWeek: s.week + 1,
                               event: "test_effects", ignore: IgnoreOutcome(.effects(.object(["rep": -3])), line: "It got worse.", resolved: true))
            quiet = s.postEvent(from: "Test", title: "Not yet due", body: "", companyID: id, options: [gain, other], expiresWeek: s.week + 5,
                                event: "test_waiting", ignore: .choice(1, "Left alone."))
        }
        let rep0 = e.state.company(id)!.reputation
        let cash0 = e.state.cash
        XCTAssertEqual(e.state.pendingEvents.count, 3)
        e.update { s, _, _ in s.week += 2 }
        e.expireEvents()
        let first = try XCTUnwrap(e.state.messages.first { $0.id == chosen })
        XCTAssertEqual(first.status, "done")
        XCTAssertEqual(first.int("pick"), 1, "the ignore outcome is the second choice, never choice 0")
        XCTAssertEqual(e.state.cash, cash0, accuracy: 0.01, "the free money was not taken")
        let second = try XCTUnwrap(e.state.messages.first { $0.id == hurt })
        XCTAssertEqual(second.status, "done")
        XCTAssertLessThan(e.state.company(id)!.reputation, rep0, "the ignore effects were applied")
        XCTAssertEqual(e.state.messages.first { $0.id == quiet }?.status, "open", "an event inside its expiry stays queued")
        XCTAssertEqual(e.state.pendingEvents.map { $0.message.id }, [quiet])
    }

    func testADecisionPostedByABusinessRuleLandsInTheOneQueue() throws {
        var (e, _) = try openCafe()
        for _ in 0..<(16 * 7) { _ = e.nextDay() }
        let open = e.state.messages.filter { $0.isPendingQuestion }
        let queued = Set(e.state.eventQueue.map { $0.id })
        for m in open { XCTAssertTrue(queued.contains(m.id), "\(m.str("ev")) \(m.actionID) is open but not queued") }
        for entry in e.state.eventQueue { XCTAssertNotNil(e.state.messages.first { $0.id == entry.id }, "queue entry without a message") }
    }

    func testNoRuleOutsideTheCorePostsAQuestionAroundTheQueue() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources")
        let walker = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let url as URL in walker where url.pathExtension == "swift" && !url.path.contains("/GameCore/") {
            let text = try String(contentsOf: url, encoding: .utf8)
            for line in text.split(separator: "\n") where line.contains("addMessage(kind: \"ask\"") || line.contains("addMessage(kind: \"decision\"") {
                offenders.append(url.lastPathComponent)
            }
        }
        XCTAssertTrue(offenders.isEmpty, "post through postEvent: \(offenders.joined(separator: ", "))")
    }

    func testEveryCatalogueEntryHasASeverityAndAnIgnoreOutcome() throws {
        let all = EventCatalogue.all
        XCTAssertGreaterThan(all.count, 450)
        var problems: [String] = []
        for d in all {
            if !d.ignoreOutcome.isDefined { problems.append("\(d.id): no ignore outcome") }
            if !EventSeverity.allCases.contains(d.severity) { problems.append("\(d.id): no severity") }
            if case .choice(let i) = d.ignoreOutcome.kind, !d.choices.isEmpty, !d.choices.indices.contains(i < 0 ? d.choices.count + i : i) {
                problems.append("\(d.id): ignore points at choice \(i) of \(d.choices.count)")
            }
        }
        XCTAssertTrue(problems.isEmpty, problems.prefix(20).joined(separator: "; "))
        XCTAssertEqual(Set(all.map { $0.id }).count, all.count, "ids are unique")
        XCTAssertTrue(all.contains { $0.severity == .serious })
    }

    func testEveryQuestionTheSimulationPostsIsInTheCatalogueWithAnOutcome() throws {
        var (e, _) = try openCafe()
        for _ in 0..<(30 * 7) { _ = e.nextDay() }
        for entry in e.state.eventQueue {
            let outcome = EventQueueRunner.outcome(for: entry)
            XCTAssertTrue(outcome.isDefined, entry.eventID)
        }
    }
}
