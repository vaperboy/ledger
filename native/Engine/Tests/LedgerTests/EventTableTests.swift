import XCTest
import GameCore
@testable import Events

final class EventTableTests: XCTestCase {
    private struct Row {
        var id: String
        var tone: String
        var weight: Double
        var options: [GameEvent.Option]
    }

    private func rows() throws -> [Row] {
        let lib = try EventLibrary.bundled()
        var out: [Row] = lib.events.values.filter { !lib.special.contains($0.id) && !EventRebalanceTests.information.contains($0.id) }
            .map { Row(id: $0.id, tone: $0.tone, weight: $0.weight, options: $0.options) }
        out += EventPack.events.map { Row(id: $0.id, tone: $0.tone, weight: $0.weight, options: $0.event.options) }
        return out
    }

    private func costs(_ fx: JSONValue) -> Bool {
        if case .object(let o) = fx["cash"], let e = o["expr"] { return e.string.contains("-") }
        for key in ["loss", "fine", "stay", "quit", "close", "writeoff", "loseR", "gamble", "collect", "bonus", "tied", "ovr", "tenant", "stock"] where !fx[key].isNull { return true }
        if fx["cash"].double < 0 || fx["raise"].double > 0 || fx["q"].double < 0 || fx["rep"].double < 0 || fx["aware"].double < 0 { return true }
        if !fx["dem"].isNull && fx["dem"][0].double < 1 || !fx["cap"].isNull && fx["cap"][0].double < 1 { return true }
        return !fx["price"].isNull && fx["price"][0].double > 1 || !fx["cogsUp"].isNull && fx["cogsUp"][0].double > 1
    }

    func testEveryEventOffersAChoice() throws {
        for r in try rows() {
            XCTAssertGreaterThanOrEqual(r.options.count, 2, "\(r.id) gives no choice")
            XCTAssertEqual(Set(r.options.map { $0.label }).count, r.options.count, "\(r.id) repeats an option")
        }
    }

    private func cash(_ fx: JSONValue) -> Double {
        if case .object(let o) = fx["cash"], let e = o["expr"] { return Formula(e.string).evaluate(["wk": 10_000, "rev": 10_000, "cash": 10_000]) }
        return fx["cash"].double
    }

    func testEveryChoiceHasAPrice() throws {
        for r in try rows() where r.options.count >= 2 {
            let most: Double = r.options.map { cash($0.effects) }.max() ?? 0
            XCTAssertTrue(r.options.contains { costs($0.effects) || cash($0.effects) < most - 1e-6 }, "\(r.id): no option costs anything")
        }
    }

    func testGoodAndBadNewsAreBalanced() throws {
        let all = try rows()
        let good: Double = all.filter { $0.tone == "good" }.reduce(0) { $0 + $1.weight }
        let bad: Double = all.filter { $0.tone == "bad" }.reduce(0) { $0 + $1.weight }
        XCTAssertGreaterThan(good, 0)
        XCTAssertEqual(bad / good, 1, accuracy: 0.2, "bad \(bad) against good \(good)")
    }
}
