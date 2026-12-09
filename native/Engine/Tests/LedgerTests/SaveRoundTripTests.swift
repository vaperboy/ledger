import XCTest
import GameCore

final class SaveRoundTripTests: XCTestCase {
    private func loadRaw(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Golden"))
        return try Data(contentsOf: url)
    }

    func testLegacySaveRoundTripsLosslessly() throws {
        for name in ["save_cafe_week3", "save_cafe_week15"] {
            let data = try loadRaw(name)
            var original = try JSONDecoder().decode(JSONValue.self, from: data)
            var originalObject = original.object
            var oldPlayer = original["player"].object
            XCTAssertNotNil(oldPlayer["age"], "the golden save still has the old age field")
            oldPlayer.removeValue(forKey: "age")
            originalObject["player"] = .object(oldPlayer)
            original = .object(originalObject)
            let state = try JSONDecoder().decode(GameState.self, from: data)
            let written = try JSONEncoder().encode(state)
            var again = try JSONDecoder().decode(JSONValue.self, from: written)
            if original["day"].isNull, again["day"].int == 0 { again["day"] = .null; var o = again.object; o.removeValue(forKey: "day"); again = .object(o) }
            var out = again.object
            let before = original.object
            let account: Double = out["cash"]?.double ?? 0
            let companyCash: Double = original["cos"].array.reduce(0.0) { $0 + $1["cash"].double }
            XCTAssertEqual(account, original["cash"].double + companyCash + original["sav"]["bal"].double, accuracy: 0.01, "\(name): no money is lost on loading")
            XCTAssertNil(out["pool"], "\(name): no pool marker is written")
            XCTAssertNil(out["sav"], "\(name): no savings pocket is written")
            for c in again["cos"].array {
                for key in ["cash", "sur", "tx", "led", "bk", "hist"] { XCTAssertTrue(c[key].isNull, "\(name): a company carries no \(key)") }
            }
            XCTAssertNil(out["startups"], "\(name): the invented startups are not written back")
            out["cash"] = before["cash"]; out["books"] = nil; out["pool"] = before["pool"]; out["sav"] = before["sav"]; out["startups"] = before["startups"]
            for (mine, theirs) in zip(again["cos"].array, original["cos"].array) {
                var c = mine.object
                var t = theirs.object
                if !theirs["bk"].isNull { XCTAssertEqual(mine["act"]["totals"], theirs["bk"], "\(name): company books move to its activity figures") }
                c["act"] = nil
                for key in ["cash", "sur", "tx", "led", "bk", "hist"] { t[key] = nil }
                XCTAssertEqual(c, t, "\(name): a company changed while loading and saving")
            }
            out["cos"] = original["cos"]
            again = .object(out)
            let differing = Set(again.object.keys).union(original.object.keys).filter { again.object[$0] != original.object[$0] }.sorted()
            XCTAssertTrue(differing.isEmpty, "\(name) changed while loading and saving: \(differing)")
            XCTAssertEqual(state.version, 5)
            XCTAssertEqual(state.homeCountryCode, "UK")
            XCTAssertEqual(state.companies.count, 1)
            XCTAssertEqual(state.companies[0].type, "cafe")
        }
    }

    func testTypedAccessors() throws {
        let state = try JSONDecoder().decode(GameState.self, from: try loadRaw("save_cafe_week15"))
        let co = state.companies[0]
        XCTAssertEqual(co.name, "Test Cafe")
        XCTAssertEqual(co.status, .open)
        XCTAssertGreaterThanOrEqual(co.staff.count, 1)
        XCTAssertEqual(state.week, 15)
        XCTAssertEqual(state.loans.first?.kind, "start")
        XCTAssertEqual(state.random.state, 15751624)
        XCTAssertFalse(state.isGameOver)
        XCTAssertGreaterThan(state.people.count, 0)
    }
}
