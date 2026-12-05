import XCTest
import GameCore
import Finance
import Businesses
@testable import SaveSystem
import Simulation

final class HeldMoneyMigrationTests: XCTestCase {
    func testAGoldenSaveWithHeldMoneyLoadsWithEverythingReleased() throws {
        let env = try SaveVersionTests.fixture("save_native_v4_held_cafe")
        XCTAssertEqual(env["version"]?.int, 4)
        let raw = try XCTUnwrap(env["state"]?.object)
        let held = try XCTUnwrap(raw[StateKey.heldMoney])
        let rows = held["rows"].array, msgs = held["msgs"].array
        XCTAssertFalse(rows.isEmpty)
        XCTAssertFalse(msgs.isEmpty)
        let (store, dir) = try SaveVersionTests.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try SaveVersionTests.place(env, in: dir)
        let loaded = try store.load()
        let heldTotal = rows.reduce(0) { $0 + $1["a"].double }
        XCTAssertNil(loaded.rest[StateKey.heldMoney])
        XCTAssertEqual(loaded.cash, (raw["cash"]?.double ?? 0) + heldTotal, accuracy: 0.01)
        XCTAssertEqual(loaded.statement.count, (raw["log"]?.array.count ?? 0) + rows.count)
        XCTAssertEqual(loaded.statement.prefix(rows.count).reduce(0) { $0 + $1.amount }, heldTotal, accuracy: 0.5)
        for m in msgs { XCTAssertTrue(loaded.inbox.contains { $0.id == m["m"]["id"].int }) }
        XCTAssertTrue(Ledger.gaps(loaded).isEmpty, "\(Ledger.gaps(loaded))")
        XCTAssertEqual(loaded.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion)
        let (data, events, marketing) = try GameEngine.loadResources()
        var e = GameEngine(state: loaded, data: data, events: events, marketing: marketing)
        for _ in 0..<14 { e.nextDay() }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        XCTAssertNil(e.state.rest[StateKey.heldMoney])
    }

    func testAWeekFromTheWeeklyTurnIsReleasedAndNotWorkedOutAgain() {
        let raw: [String: JSONValue] = [
            "week": 5, "day": 2, "pool": .bool(true), "cash": 10_000, "flow": .object(["me": 10_000]), "log": .array([]),
            "cos": .array([.object(["id": 1001, "st": "open", "sur": 0])]),
            "inbox": .array([]),
            StateKey.heldMoney: .object(["rows": .array([.object(["a": 800, "l": "Sale", "co": 0, "d": 3])]),
                                         "co": .array([.array([1001, 700, 0])]),
                                         "msgs": .array([.object(["m": .object(["id": 7, "title": "Later"]), "d": 4])]),
                                         "news": .array([.object(["n": .object(["t": "Old news"]), "d": 5])])]),
        ]
        let s = HeldMoneyMigration.released(raw)
        let companyLeft = 700 - jsRound(700.0 * 3 / 7)
        XCTAssertNil(s[StateKey.heldMoney])
        XCTAssertEqual(s["cash"]?.double ?? 0, 10_000 + 800 + companyLeft, accuracy: 0.001)
        XCTAssertEqual(s["flow"]?["me"].double ?? 0, 10_800, accuracy: 0.001)
        XCTAssertEqual(s["flow"]?["co1001"].double ?? 0, companyLeft, accuracy: 0.001)
        XCTAssertEqual(s["cos"]?[0]["sur"].double ?? 0, companyLeft, accuracy: 0.001)
        XCTAssertEqual(s["log"]?.array.first?["a"].double, 800)
        XCTAssertEqual(s["inbox"]?.array.first?["id"].int, 7)
        XCTAssertEqual(s[StateKey.news]?.array.first?["t"].string, "Old news")
        XCTAssertEqual(s[StateKey.weekWorkedOutUntil]?.int, 6)
    }

    func testASaveWithNothingHeldOnlyLosesTheEmptyKey() {
        let raw: [String: JSONValue] = ["week": 3, "day": 1, "cash": 500, "pool": .bool(true),
                                        StateKey.heldMoney: .object(["v": 2, "rows": .array([]), "co": .array([]), "msgs": .array([]), "news": .array([])])]
        var expected = raw
        expected[StateKey.heldMoney] = nil
        XCTAssertEqual(HeldMoneyMigration.released(raw), expected)
    }
}
