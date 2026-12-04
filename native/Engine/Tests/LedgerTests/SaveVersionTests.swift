import XCTest
import GameCore
import Finance
import Businesses
@testable import SaveSystem
import Simulation

final class SaveVersionTests: XCTestCase {
    struct Money: Equatable {
        var cash: Double
        var openingCash: Double
        var loans: Double
        var books: [String: Double]
        var statement: Double
        var netWorth: [Double]
    }

    static func money(raw s: [String: JSONValue]) -> Money {
        var books: [String: Double] = [:]
        for co in s["cos"]?.array ?? [] { for (k, v) in co["bk"]["t"].object { books[k, default: 0] += v.double } }
        return Money(cash: s["cash"]?.double ?? 0, openingCash: s["cash0"]?.double ?? 0,
                     loans: (s["loans"]?.array ?? []).reduce(0) { $0 + $1["bal"].double }, books: books,
                     statement: (s["log"]?.array ?? []).reduce(0) { $0 + $1["a"].double }, netWorth: s["hist"]?["nw"].array.map { $0.double } ?? [])
    }

    static func money(_ s: GameState) -> Money {
        var books: [String: Double] = [:]
        for co in s.companies { for (k, v) in co.books.total { books[k, default: 0] += v } }
        return Money(cash: s.cash, openingCash: s.openingCash, loans: s.loans.reduce(0) { $0 + $1.balance }, books: books,
                     statement: s.statement.reduce(0) { $0 + $1.amount }, netWorth: s.netWorthHistory)
    }

    static func fixture(_ name: String) throws -> [String: JSONValue] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "ledgersave", subdirectory: "Golden"))
        return try XCTUnwrap(JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: url)).object as [String: JSONValue]?)
    }

    static func store() throws -> (SaveStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ledger-versions-\(UUID().uuidString)")
        return (try SaveStore(directory: dir), dir)
    }

    static func place(_ envelope: [String: JSONValue], in dir: URL, slot: String = "current") throws {
        try JSONEncoder().encode(JSONValue.object(envelope)).write(to: dir.appendingPathComponent("\(slot).ledgersave"))
    }

    static func written(_ dir: URL, slot: String = "current") throws -> [String: JSONValue] {
        try XCTUnwrap(JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: dir.appendingPathComponent("\(slot).ledgersave"))).object as [String: JSONValue]?)
    }

    func testVersionsRunFromTheBaseToTheCurrentOne() throws {
        XCTAssertEqual(NativeSaveFormat.baseVersion, 2)
        XCTAssertEqual(NativeSaveFormat.currentVersion, NativeSaveFormat.baseVersion + SaveMigrations.steps.count)
        XCTAssertEqual(try NativeSaveFormat.check([:]), NativeSaveFormat.baseVersion)
        XCTAssertEqual(try NativeSaveFormat.check(["version": .number(Double(NativeSaveFormat.baseVersion))]), NativeSaveFormat.baseVersion)
        XCTAssertEqual(try NativeSaveFormat.check(["version": .number(Double(NativeSaveFormat.currentVersion))]), NativeSaveFormat.currentVersion)
        XCTAssertThrowsError(try NativeSaveFormat.check(["version": .number(Double(NativeSaveFormat.baseVersion - 1))]))
        XCTAssertThrowsError(try NativeSaveFormat.check(["version": .number(Double(NativeSaveFormat.currentVersion + 1))])) {
            XCTAssertEqual($0 as? SaveError, .newerThanThisApp(NativeSaveFormat.currentVersion + 1))
        }
        XCTAssertEqual(NativeSaveFormat.stateVersion([:]), NativeSaveFormat.baseVersion)
    }

    func testOnlyStepsNewerThanTheSaveRunAndTheResultIsStamped() {
        let ended: JSONValue = .object(["ev": .array([.object(["cc": "UK", "end": 3])])])
        let old: [String: JSONValue] = ["week": 10, StateKey.weatherEvents: ended]
        let fromBase = NativeSaveFormat.upgrade(old, from: NativeSaveFormat.baseVersion)
        XCTAssertEqual(fromBase[StateKey.weatherEvents]?["ev"].array.count, 0)
        XCTAssertEqual(fromBase[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion)
        let fromCurrent = NativeSaveFormat.upgrade(old, from: NativeSaveFormat.currentVersion)
        XCTAssertEqual(fromCurrent[StateKey.weatherEvents], ended)
        XCTAssertEqual(fromCurrent[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion)
    }

    func assertGoldenRoundTrip(_ name: String, versioned: Bool) throws {
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"] != nil, versioned, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        XCTAssertNil(raw[StateKey.saveVersion], name)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        XCTAssertEqual(store.slots().first?.summary?.week, raw["week"]?.int, name)
        let loaded = try store.load()
        XCTAssertEqual(Self.money(loaded), Self.money(raw: raw), name)
        XCTAssertGreaterThan(Self.money(loaded).cash, 0, name)
        XCTAssertFalse(Self.money(loaded).books.isEmpty, name)
        XCTAssertEqual(loaded.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion, name)
        try store.save(loaded, summary: store.summary(of: loaded, trades: try TradeCatalog.bundled()))
        let file = try Self.written(dir)
        XCTAssertEqual(file["version"]?.int, NativeSaveFormat.currentVersion, name)
        XCTAssertEqual(file["state"]?[StateKey.saveVersion].int, NativeSaveFormat.currentVersion, name)
        XCTAssertEqual(Self.money(raw: try XCTUnwrap(file["state"]?.object)), Self.money(raw: raw), name)
        let again = try store.load()
        XCTAssertEqual(again, loaded, name)
        XCTAssertEqual(Self.money(again), Self.money(raw: raw), name)
        XCTAssertTrue(Ledger.gaps(again).map(\.holder) == Ledger.gaps(loaded).map(\.holder), name)
    }

    func testCurrentFormatGoldenSaveLoadsAndRoundTripsMoney() throws {
        try assertGoldenRoundTrip("save_native_v2_cafe", versioned: true)
    }

    func testVersionlessGoldenSaveLoadsAsTheBaseVersionAndRoundTripsMoney() throws {
        try assertGoldenRoundTrip("save_native_unversioned_barber", versioned: false)
    }

    func testVersionlessStateTextImportsThroughThePipeline() throws {
        let raw = try XCTUnwrap(Self.fixture("save_native_v2_cafe")["state"]?.object)
        let text = try XCTUnwrap(String(data: JSONEncoder().encode(JSONValue.object(raw)), encoding: .utf8))
        let state = try LegacyImporter.importText(text)
        XCTAssertEqual(Self.money(state), Self.money(raw: raw))
        XCTAssertEqual(state.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion)
        var newer = raw
        newer[StateKey.saveVersion] = .number(Double(NativeSaveFormat.currentVersion + 1))
        let newerText = try XCTUnwrap(String(data: JSONEncoder().encode(JSONValue.object(newer)), encoding: .utf8))
        XCTAssertThrowsError(try LegacyImporter.importText(newerText)) { XCTAssertEqual($0 as? SaveError, .newerThanThisApp(NativeSaveFormat.currentVersion + 1)) }
    }

    static func grow(_ s: inout [String: JSONValue]) {
        let week = s["week"]?.int ?? 0
        s[StateKey.weatherEvents] = .object(["ev": .array([
            .object(["cc": "UK", "t": "heat", "f": 1.2, "w0": .number(Double(week - 30)), "end": .number(Double(week - 20))]),
            .object(["cc": "UK", "t": "storm", "f": 0.8, "w0": .number(Double(week - 2)), "end": .number(Double(week + 3))]),
        ]), "prep": .object([:]), "sent": .object([:])])
        s[StateKey.richListAwards] = .object(["won": .array([]), "years": .array((0..<45).map { .object(["y": .number(Double(1990 + $0))]) })])
        var cos = s["cos"]?.array ?? []
        var sold = cos[0]
        sold["id"] = 999_001
        sold["st"] = "sold"
        sold[CompanyKey.ledger] = .object(Dictionary(uniqueKeysWithValues: (0..<200).map { ("w\(week - 199 + $0)", JSONValue.array([.array([1, 1, "rev", "Sale", "", 0])])) }))
        cos.append(sold)
        s["cos"] = .array(cos)
    }

    static func assertCapped(_ s: [String: JSONValue], file: StaticString = #filePath, line: UInt = #line) {
        let week = s["week"]?.int ?? 0
        XCTAssertEqual(s[StateKey.weatherEvents]?["ev"].array.map { $0["t"].string }, ["storm"], file: file, line: line)
        XCTAssertEqual(s[StateKey.richListAwards]?["years"].array.count, SaveGrowth.awardYearsKept, file: file, line: line)
        XCTAssertEqual(s[StateKey.richListAwards]?["years"].array.last?["y"].int, 2034, file: file, line: line)
        let sold = s["cos"]?.array.first { $0["id"].int == 999_001 }
        XCTAssertEqual(sold?[CompanyKey.ledger].object.count, AccountingLedger.keepWeeks, file: file, line: line)
        XCTAssertNotNil(sold?[CompanyKey.ledger]["w\(week)"].array.first, file: file, line: line)
        let live = s["cos"]?.array.first { $0["st"].string == "open" }
        XCTAssertFalse(live?[CompanyKey.ledger].object.isEmpty ?? true, file: file, line: line)
    }

    func testGrowingListsAreCappedByTheMigration() throws {
        var env = try Self.fixture("save_native_v2_cafe")
        var raw = try XCTUnwrap(env["state"]?.object)
        Self.grow(&raw)
        env["state"] = .object(raw)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        let loaded = try store.load()
        Self.assertCapped(try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(loaded)).object)
        XCTAssertEqual(Self.money(loaded).cash, Self.money(raw: raw).cash)
        XCTAssertEqual(Self.money(loaded).loans, Self.money(raw: raw).loans)
    }

    func testGrowingListsAreCappedOnWriteAndInTheWeeklyTrim() throws {
        let env = try Self.fixture("save_native_v2_cafe")
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        var raw = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(try store.load())).object
        Self.grow(&raw)
        let state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(JSONValue.object(raw)))
        try store.save(state, summary: store.summary(of: state, trades: try TradeCatalog.bundled()))
        Self.assertCapped(try XCTUnwrap(Self.written(dir)["state"]?.object))
        var capped = state
        SaveGrowth.cap(&capped)
        XCTAssertEqual(try store.load(), capped)
        var weekly = state
        SaveTrim.weekly(&weekly)
        Self.assertCapped(try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(weekly)).object)
    }
}
