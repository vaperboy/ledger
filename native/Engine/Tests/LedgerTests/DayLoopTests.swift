import XCTest
import GameCore
@testable import Simulation

final class DayLoopTests: XCTestCase {
    private func seeded() throws -> GameEngine {
        var e = try GameEngine.showcase(wealthy: false)
        let loop: JSONValue = .object([
            "fx": .array([.object(["t": "Price cut", "l": "Price cut: +18 customers", "c": 18, "g": true])]),
            "drops": .array([
                .object(["id": "a", "k": "box", "r": "epic"]),
                .object(["id": "b", "k": "event", "t": "Bulk order", "l": "A buyer wants forty units.", "y": "Take", "s": "Skip"]),
                .object(["id": "c", "k": "gold", "a": 5]),
            ]),
        ])
        e.update { (s: inout GameState, _, _) -> Void in s.rest[GameEngine.dayLoopKey] = loop }
        return e
    }

    func testEffectsAndDropsReadFromTheState() throws {
        let e = try seeded()
        XCTAssertEqual(e.dayEffects, [DayEffect(title: "Price cut", line: "Price cut: +18 customers", customers: 18, good: true)])
        XCTAssertEqual(e.dayDrops.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(e.dayDrops.first?.kind, .box(.epic))
        XCTAssertEqual(e.dayDrops.last?.kind, .gold(5))
    }

    func testSettlingAnEventRemovesOnlyThatDrop() throws {
        var e = try seeded()
        XCTAssertTrue(e.settleDayEvent(id: "b", take: true))
        XCTAssertEqual(e.dayDrops.map(\.id), ["a", "c"])
        XCTAssertFalse(e.settleDayEvent(id: "b", take: false))
    }

    func testNoLoopMeansNothingToShow() throws {
        let e = try GameEngine.showcase(wealthy: false)
        XCTAssertTrue(e.dayEffects.isEmpty)
        XCTAssertTrue(e.dayDrops.isEmpty)
    }
}
