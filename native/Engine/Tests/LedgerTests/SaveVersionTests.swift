import XCTest
import GameCore
import Finance
import Businesses
import Countries
import Events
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
        for (k, v) in (s["books"]?["totals"]["t"].object ?? [:]) { books[k] = v.double }
        return Money(cash: s["cash"]?.double ?? 0, openingCash: s["cash0"]?.double ?? 0,
                     loans: (s["loans"]?.array ?? []).reduce(0) { $0 + $1["bal"].double }, books: books,
                     statement: (s["log"]?.array ?? []).reduce(0) { $0 + $1["a"].double }, netWorth: s["hist"]?["nw"].array.map { $0.double } ?? [])
    }

    static func money(_ s: GameState) -> Money {
        Money(cash: s.cash, openingCash: s.openingCash, loans: s.loans.reduce(0) { $0 + $1.balance }, books: s.books.total,
              statement: s.statement.reduce(0) { $0 + $1.amount }, netWorth: s.netWorthHistory)
    }

    static func hoursPaidBack(_ s: GameState) -> Double {
        s.statement.filter { $0.baseLabel == ServiceHelp.refundLabel }.reduce(0) { $0 + $1.amount }
    }

    static func hoursHeld(raw s: [String: JSONValue]) -> Double {
        (s["hold"]?.array ?? []).filter { $0["k"].string == "stockLot" && ServiceHelp.isService(GoodID(rawValue: $0["d"][MarketStockDetail.good].string)) }
            .reduce(0) { $0 + $1["d"]["sq"].double * $1["d"]["su"].double }
    }

    static func assertOnlyHoursWerePaidBack(_ loaded: Money, paid: Double, raw: [String: JSONValue], _ name: String = "", file: StaticString = #filePath, line: UInt = #line) {
        var kept = loaded
        let before = money(raw: raw)
        XCTAssertEqual(loaded.cash - before.cash, paid, accuracy: 1, name, file: file, line: line)
        XCTAssertEqual(loaded.statement - before.statement, paid, accuracy: 0.01, name, file: file, line: line)
        let held = hoursHeld(raw: raw)
        if held > 0 { XCTAssertEqual(paid, held, accuracy: 1, name, file: file, line: line) }
        kept.cash = before.cash
        kept.statement = before.statement
        XCTAssertEqual(kept, before, name, file: file, line: line)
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
        XCTAssertEqual(NativeSaveFormat.baseVersion, 17)
        XCTAssertEqual(NativeSaveFormat.currentVersion, NativeSaveFormat.baseVersion + SaveMigrations.steps.count)
        XCTAssertEqual(try NativeSaveFormat.check(["version": .number(Double(NativeSaveFormat.baseVersion))]), NativeSaveFormat.baseVersion)
        XCTAssertEqual(try NativeSaveFormat.check(["version": .number(Double(NativeSaveFormat.currentVersion))]), NativeSaveFormat.currentVersion)
        XCTAssertThrowsError(try NativeSaveFormat.check([:])) { XCTAssertEqual($0 as? SaveError, .olderThanThisApp(NativeSaveFormat.unversioned)) }
        XCTAssertThrowsError(try NativeSaveFormat.check(["version": .number(Double(NativeSaveFormat.baseVersion - 1))])) {
            XCTAssertEqual($0 as? SaveError, .olderThanThisApp(NativeSaveFormat.baseVersion - 1))
        }
        XCTAssertThrowsError(try NativeSaveFormat.check(["version": .number(Double(NativeSaveFormat.currentVersion + 1))])) {
            XCTAssertEqual($0 as? SaveError, .newerThanThisApp(NativeSaveFormat.currentVersion + 1))
        }
        XCTAssertEqual(NativeSaveFormat.stateVersion([:]), NativeSaveFormat.unversioned)
    }

    func testOnlyStepsNewerThanTheSaveRunAndTheResultIsStamped() {
        let step = SaveMigration("mark") { state in
            var s = state
            s["marks"] = .number((s["marks"]?.double ?? 0) + 1)
            return s
        }
        let old: [String: JSONValue] = ["week": 10]
        let fromBase = NativeSaveFormat.upgrade(old, from: NativeSaveFormat.baseVersion, steps: [step])
        XCTAssertEqual(fromBase["marks"]?.int, 1)
        let fromNext = NativeSaveFormat.upgrade(old, from: NativeSaveFormat.baseVersion + 1, steps: [step])
        XCTAssertNil(fromNext["marks"])
        XCTAssertEqual(fromNext[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion)
        XCTAssertEqual(NativeSaveFormat.upgrade(old, from: NativeSaveFormat.currentVersion)[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion)
    }

    func testCurrentFormatGoldenSaveLoadsAndRoundTripsMoney() throws {
        let name = "save_native_v26_cafe"
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"]?.int, NativeSaveFormat.currentVersion, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        XCTAssertEqual(raw[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion, name)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        XCTAssertEqual(store.currentSummary()?.week, raw["week"]?.int, name)
        let loaded = try store.load()
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, name)
        XCTAssertGreaterThan(Self.money(loaded).cash, 0, name)
        XCTAssertFalse(Self.money(loaded).books.isEmpty, name)
        try store.save(loaded, summary: store.summary(of: loaded, trades: try TradeCatalog.bundled()))
        let file = try Self.written(dir)
        XCTAssertEqual(file["version"]?.int, NativeSaveFormat.currentVersion, name)
        Self.assertOnlyHoursWerePaidBack(Self.money(raw: try XCTUnwrap(file["state"]?.object)), paid: Self.hoursPaidBack(loaded), raw: raw, name)
        let again = try store.load()
        XCTAssertEqual(again, loaded, name)
        Self.assertOnlyHoursWerePaidBack(Self.money(again), paid: Self.hoursPaidBack(again), raw: raw, name)
        XCTAssertTrue(Ledger.gaps(again).map(\.holder) == Ledger.gaps(loaded).map(\.holder), name)
    }

    func testTheSaveFromBeforeTheOneGoodsMarketLoadsItsStockOnOnePriceList() throws {
        let name = "save_native_v23_cafe"
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"]?.int, 23, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        let loaded = try store.load()
        XCTAssertEqual(loaded.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion, name)
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, name)
        func value(_ holdings: [JSONValue]) -> Double { holdings.filter { $0["k"].string == "stockLot" }.reduce(0) { $0 + $1["d"]["sq"].double * $1["d"]["su"].double } }
        let before = value(raw["hold"]?.array ?? [])
        let after = loaded.holdings.records.filter { $0.ref.kind == .stockLot }.reduce(0) { $0 + ($1.detail[MarketStockDetail.quantity]?.double ?? 0) * ($1.detail[MarketStockDetail.unitCost]?.double ?? 0) }
        XCTAssertGreaterThan(before, 0)
        XCTAssertEqual(after, before - Self.hoursPaidBack(loaded), accuracy: 1)
    }

    func testThePreviousVersionTwentyTwoGoldenSaveLoadsThroughTheUpgradeAndKeepsItsMoney() throws {
        let name = "save_native_v22_cafe"
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"]?.int, 22, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        let loaded = try store.load()
        XCTAssertEqual(loaded.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion, name)
        XCTAssertEqual(NativeSaveFormat.currentVersion, 26)
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, name)
    }

    func testThePreviousVersionTwentyFourGoldenSaveLoadsThroughTheUpgradeAndKeepsItsMoney() throws {
        let name = "save_native_v24_cafe"
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"]?.int, 24, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        let loaded = try store.load()
        XCTAssertEqual(loaded.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion, name)
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, name)
    }

    func testThePreviousVersionTwentyFiveGoldenSaveLoadsThroughTheUpgradeAndKeepsItsMoney() throws {
        let name = "save_native_v25_cafe"
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"]?.int, 25, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        let loaded = try store.load()
        XCTAssertEqual(loaded.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion, name)
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, name)
    }

    func testASaveFromTheLiveVersionKeepsEverythingAndPlaysThirtyDays() throws {
        let name = "save_native_v24_live"
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"]?.int, 24, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        let loaded = try store.load()
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, name)
        func companies(_ list: [JSONValue]) -> [String] { list.map { "\($0["id"].int) \($0["name"].string) \($0["st"].string) \($0["mgr"]["npc"].int) \($0["capital"].double)" } }
        XCTAssertEqual(companies(loaded.companies.map { JSONValue.object($0.raw) }), companies(raw["cos"]?.array ?? []), name)
        XCTAssertEqual(loaded.companies.count, 3, name)
        let held: [JSONValue] = raw["hold"]?.array ?? []
        for kind in [AssetKind.plot, .building, .equipment, .employmentContract] {
            let before = Set(held.filter { $0["k"].string == kind.rawValue }.map { $0["id"].int })
            let after = Set(loaded.holdings.records.filter { $0.ref.kind == kind }.map { $0.ref.id })
            XCTAssertFalse(before.isEmpty, "\(name) \(kind)")
            XCTAssertEqual(after, before, "\(name) \(kind)")
        }
        func worth(_ lots: [JSONValue]) -> [String: Double] {
            lots.reduce(into: [:]) { $0["\($1[MarketStockDetail.business].int) \($1[MarketStockDetail.good].string)", default: 0] += $1[MarketStockDetail.quantity].double * $1[MarketStockDetail.unitCost].double }
        }
        let goods = worth(held.filter { $0["k"].string == "stockLot" && !ServiceHelp.isService(GoodID(rawValue: $0["d"][MarketStockDetail.good].string)) }.map { $0["d"] })
        let kept = worth(loaded.holdings.records.filter { $0.ref.kind == .stockLot }.map { JSONValue.object($0.detail) })
        XCTAssertEqual(kept.keys.sorted(), goods.keys.sorted(), name)
        XCTAssertFalse(goods.isEmpty, name)
        for (key, value) in goods { XCTAssertEqual(kept[key] ?? 0, value, accuracy: 1, "\(name) \(key)") }
        XCTAssertEqual(Set(loaded.people.keys.map { "\($0)" }).isSuperset(of: (raw["npcs"]?.object ?? [:]).keys), true, name)

        let fresh = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 23)
        var e = GameEngine(state: loaded, data: fresh.data, events: fresh.events, marketing: fresh.marketing)
        for day in 1...30 {
            _ = e.nextDay()
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(name) day \(day) \(Ledger.gaps(e.state))")
            XCTAssertTrue(e.state.cash.isFinite, "\(name) day \(day)")
        }
        XCTAssertEqual(e.state.companies.map(\.id), loaded.companies.map(\.id), name)
        XCTAssertGreaterThan(e.state.week, loaded.week + 3, name)
        try store.save(e.state, summary: store.summary(of: e.state, trades: try TradeCatalog.bundled()))
        XCTAssertEqual(try store.load(), e.state, name)
    }

    func testASaveWithOldPoliciesAndOpenClaimsOpensRefundsSettlesAndForgetsThem() throws {
        let name = "save_native_v23_policies"
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"]?.int, 23, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        let before = Self.money(raw: raw)
        let oldCompany = try XCTUnwrap(raw["cos"]?.array.first)
        let owed = try XCTUnwrap(raw["clm"]?.array).reduce(0) { $0 + $1["ok"].double }
        let day = raw["day"]?.int ?? 0
        let weekly = oldCompany["polNo"].object.reduce(0) { sum, entry in
            sum + entry.value["p"].double * Double(entry.key == "stock" ? (7 - day) % 7 : (oldCompany["id"].int % 7 - day + 7) % 7) / 7
        }
        let refund = weekly.rounded()
        XCTAssertGreaterThan(refund, 0)

        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        let loaded = try store.load()
        let company = try XCTUnwrap(loaded.company(oldCompany["id"].int))
        XCTAssertEqual(loaded.cash - before.cash - Self.hoursPaidBack(loaded), refund + owed, accuracy: 2)
        XCTAssertEqual(loaded.loans.reduce(0) { $0 + $1.balance }, before.loans)
        XCTAssertTrue(Cover.held(company).isEmpty)
        for key in ["insOld", "polOld", "insOwn"] { XCTAssertTrue(company.value(key).isNull, key) }
        XCTAssertTrue(company.value(Cover.records).object.isEmpty)
        let claims = Claims.all(loaded)
        XCTAssertEqual(claims.map(\.product), ["fire", "theft", "claims"])
        XCTAssertTrue(claims.allSatisfy { !$0.isOpen })
        let notes = loaded.messages.filter { $0.title == "Your old insurance has ended" }
        XCTAssertEqual(notes.count, 1)
        XCTAssertTrue(notes[0].body.contains("{m:\(Int(refund))}"), notes[0].body)

        let again = try store.load()
        XCTAssertEqual(again.cash, loaded.cash)
        try store.save(loaded, slot: "current", summary: SaveSummary(playerName: loaded.player.name, countryCode: loaded.homeCountryCode, week: loaded.week, netWorth: 0, companies: 1, savedAt: Date(), companyName: nil, day: loaded.day, trend: []))
        let second = try store.load()
        XCTAssertEqual(Self.money(second), Self.money(loaded))
        XCTAssertEqual(second.messages.filter { $0.title == "Your old insurance has ended" }.count, 1)
        var later = second
        later.week += 3
        Claims.runDay(&later)
        XCTAssertEqual(later.cash, loaded.cash)
    }

    func testAVersionTwentyTwoSaveWithAPendingDecisionLoadsIntoTheEventQueue() throws {
        let env = try Self.fixture("save_native_v22_cafe")
        var raw = try XCTUnwrap(env["state"]?.object)
        var messages = raw["msgs"]?.array ?? []
        let open: JSONValue = .object(["id": 9_001, "kind": "decision", "from": "Test", "title": "Old question", "body": "", "co": 0, "status": "open", "ev": "g_review",
                                       "opts": .array([.option("Yes"), .option("No")]), "exp": 9_999, "w": 5])
        let answered: JSONValue = .object(["id": 9_002, "kind": "decision", "from": "Test", "title": "Old answer", "body": "", "co": 0, "status": "done", "ev": "g_review",
                                           "opts": .array([.option("Yes")]), "pick": 0, "w": 4])
        messages.append(contentsOf: [open, answered])
        raw["msgs"] = .array(messages)
        raw.removeValue(forKey: StateKey.eventQueue)
        let upgraded = NativeSaveFormat.upgrade(raw, from: 22)
        let state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(JSONValue.object(upgraded)))
        let queuedIDs = state.eventQueue.map(\.id)
        XCTAssertTrue(queuedIDs.contains(9_001), "the open question waits in the queue")
        XCTAssertFalse(queuedIDs.contains(9_002), "an answered one does not")
        XCTAssertEqual(state.pendingEvents.first { $0.message.id == 9_001 }?.event.eventID, "g_review")
    }

    func testThePreviousFormatGoldenSaveLoadsThroughTheUpgradeAndKeepsItsMoney() throws {
        let name = "save_native_v17_cafe"
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"]?.int, 17, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        let loaded = try store.load()
        XCTAssertEqual(loaded.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion, name)
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, name)
    }

    func testThePreviousVersionTwentyOneGoldenSaveLoadsThroughTheUpgradeAndKeepsItsMoney() throws {
        let name = "save_native_v21_cafe"
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"]?.int, 21, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        let loaded = try store.load()
        XCTAssertEqual(loaded.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion, name)
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, name)
        XCTAssertEqual(loaded.companies.count, raw["cos"]?.array.count, name)
    }

    func testTheOneStoreUpgradeDropsTheCompanyRetainedCashCopyAndMovesNoMoney() throws {
        let env = try Self.fixture("save_native_v21_cafe")
        var raw = try XCTUnwrap(env["state"]?.object)
        var companies = try XCTUnwrap(raw["cos"]?.array)
        var company = companies[0].object
        var activity = try XCTUnwrap(company["act"]?.object)
        activity["retained"] = 12_345
        activity["history"] = .array((activity["history"]?.array ?? []).map { month in
            var m = month.object
            m["ret"] = 678
            return .object(m)
        })
        company["act"] = .object(activity)
        companies[0] = .object(company)
        raw["cos"] = .array(companies)
        let upgraded = NativeSaveFormat.upgrade(raw, from: 21)
        let after = try XCTUnwrap(upgraded["cos"]?.array.first?.object["act"]?.object)
        XCTAssertNil(after["retained"])
        for month in after["history"]?.array ?? [] { XCTAssertNil(month.object["ret"]) }
        XCTAssertEqual(after["totals"], activity["totals"])
        XCTAssertEqual(upgraded["cash"], raw["cash"])
        XCTAssertEqual(upgraded["cash0"], raw["cash0"])
        let state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(JSONValue.object(upgraded)))
        XCTAssertEqual(Self.money(state), Self.money(raw: raw))
    }

    func testTheVersionEighteenGoldenSaveLoadsThroughTheUpgradeAndKeepsItsMoney() throws {
        let name = "save_native_v18_cafe"
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"]?.int, 18, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        let loaded = try store.load()
        XCTAssertEqual(loaded.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion, name)
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, name)
    }

    func testTheVersionNineteenGoldenSaveLoadsThroughTheUpgradeAndKeepsItsMoney() throws {
        let name = "save_native_v19_cafe"
        let env = try Self.fixture(name)
        XCTAssertEqual(env["version"]?.int, 19, name)
        let raw = try XCTUnwrap(env["state"]?.object)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        let loaded = try store.load()
        XCTAssertEqual(loaded.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion, name)
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, name)
    }

    func testTheOneMessageStoreUpgradeMovesEveryOldChannelInOnceAndMovesNoMoney() throws {
        let env = try Self.fixture("save_native_v19_cafe")
        var raw = try XCTUnwrap(env["state"]?.object)
        let week: Int = raw["week"]?.int ?? 0
        let oldInbox: [JSONValue] = raw["inbox"]?.array ?? []
        raw["inbox"] = .array(oldInbox + [
            .object(["id": 3, "kind": "info", "from": "Cafe", "title": "Parcel arrived", "body": "", "co": 0, "tone": "n", "status": "done", "w": .number(Double(week))])
        ])
        raw["news"] = .array([
            .object(["w": .number(Double(week)), "t": "Parcel arrived", "tone": "n"]),
            .object(["w": .number(Double(week)), "t": "Electricity is 5% dearer than three months ago.", "tone": "bad"])
        ])
        raw["rep"] = .object(["ev": .array([
            .object(["t": "Parcel arrived", "tone": "n", "co": 0]),
            .object(["t": "A worker left the farm", "tone": "bad", "co": 0])
        ]), "w": .number(Double(week)), "from": .number(Double(week)), "nw0": 0, "cash0": 0])
        raw["feedD"] = .array([.object(["w": .number(Double(week)), "d": 0, "t": "A worker left the farm", "tone": "bad", "co": 0])])
        raw["evj"] = .array([.object(["k": "note", "id": 0, "f": "", "t": "x", "b": "", "tone": "n", "co": 0, "rt": "report", "w": .number(Double(week))])])
        let upgraded = NativeSaveFormat.upgrade(raw, from: 19)
        for key in ["inbox", "news", "feedD", "evj"] { XCTAssertNil(upgraded[key], key) }
        XCTAssertNil(upgraded["rep"]?["ev"].array.first, "the report keeps no lines of its own")
        let state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(JSONValue.object(upgraded)))
        let titles = state.messages.map { $0.title }
        XCTAssertEqual(titles.filter { $0 == "Parcel arrived" }.count, 1)
        XCTAssertEqual(titles.filter { $0 == "A worker left the farm" }.count, 1)
        XCTAssertEqual(titles.filter { $0.hasPrefix("Electricity is") }.count, 1)
        XCTAssertEqual(state.messages.count, Set(state.messages.map { $0.id }).count, "ids stay unique")
        XCTAssertTrue(state.worldNews.contains { $0.title.hasPrefix("Electricity is") })
        XCTAssertTrue(state.reportLines.contains { $0.title == "A worker left the farm" })
        XCTAssertTrue(state.journalIsEmpty, "nothing old is replayed as a fresh event")
        XCTAssertEqual(Self.money(state), Self.money(raw: raw))
    }

    func testOldRivalListsAreRetiredByTheUpgradeWithoutMovingMoneyOrMarketPressure() throws {
        let env = try Self.fixture("save_native_v18_cafe")
        var raw = try XCTUnwrap(env["state"]?.object)
        var markets = try XCTUnwrap(raw[StateKey.cityMarkets]?.object)
        let marketKey = try XCTUnwrap(markets.keys.sorted().first)
        var market = markets[marketKey]?.object ?? [:]
        let pressureBefore = [market["n"], market["pi"], market["str"]]
        market["riv"] = .array([.object(["id": 9_100_001, "name": "Old Rival", "owner": "Old Owner", "size": 1, "pm16": 0.9])])
        market["hire"] = .object(["until": 99, "f": 1.05])
        market["vac"] = 40
        market["gone"] = 2
        markets[marketKey] = .object(market)
        raw[StateKey.cityMarkets] = .object(markets)
        raw["rivals"] = .object(["watch": .array([.number(9_100_001)])])
        raw["g27"] = .object(["g": .object(["g1": .object(["name": "Acme Group"])])])
        raw["st27"] = .array([.object(["g": "g1", "pct": 0.1, "cost": 1_000, "w": 3])])
        raw["rvs"] = .object(["x": 1])
        var companies = try XCTUnwrap(raw["cos"]?.array)
        var company = companies[0].object
        company["price"] = -3
        company["flags"] = .object(["pw": .object(["prev": 1, "end": 99]), "lastCall": 4, "plSeen": 0])
        companies[0] = .object(company)
        raw["cos"] = .array(companies)
        var inbox = raw["inbox"]?.array ?? []
        inbox.append(.object(["id": 99_001, "kind": "decision", "from": "Old Rival", "title": "Old Rival is cutting prices", "status": "open", "ev": "rival_call", "w": 11]))
        inbox.append(.object(["id": 99_002, "kind": "info", "from": "Market", "title": "Kept", "status": "done", "ev": "rival_call", "w": 11]))
        raw["inbox"] = .array(inbox)
        var old = env
        old["state"] = .object(raw)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(old, in: dir)
        let loaded = try store.load()
        for key in ["rivals", "g27", "st27", "rvs"] { XCTAssertNil(loaded.rest[key], key) }
        let market2 = try XCTUnwrap(loaded.rest[StateKey.cityMarkets]?[marketKey].object)
        for key in ["riv", "hire", "vac", "gone"] { XCTAssertNil(market2[key], key) }
        XCTAssertEqual([market2["n"], market2["pi"], market2["str"]], pressureBefore, "the crowd keeps its size, price and strength")
        let first = try XCTUnwrap(loaded.companies.first)
        XCTAssertEqual(first.priceLevel, 1, "a running price war is ended and the old price comes back")
        XCTAssertTrue(first.value(CompanyKey.flags)["pw"].isNull)
        XCTAssertFalse(loaded.messages.contains { $0.id == 99_001 }, "an open rival call is withdrawn")
        XCTAssertTrue(loaded.messages.contains { $0.id == 99_002 }, "a finished message stays")
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, "no money moved")
    }

    func testOldSaleListingsAreClosedByTheUpgradeWithoutMovingMoneyAndTheOwnerIsTold() throws {
        let env = try Self.fixture("save_native_v17_cafe")
        var raw = try XCTUnwrap(env["state"]?.object)
        let company = try XCTUnwrap(raw["cos"]?.array.first)
        let id = company["id"].int
        raw[StateKey.saleListings] = .array([.object(["co": .number(Double(id)), "m": "private", "w0": 3, "d0": 1, "pct": 100, "pl": 400,
                                                      "offers": .array([.object(["id": 5, "name": "Bea", "price": 90_000, "exp": 99, "ctr": 0, "pcode": "PB"])])])])
        var old = env
        old["state"] = .object(raw)
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(old, in: dir)
        var loaded = try store.load()
        XCTAssertNil(loaded.rest[StateKey.saleListings], "the old sale record is gone")
        XCTAssertEqual(loaded.rest[StateKey.closedSaleListings]?.array.first?["co"].int, id)
        Self.assertOnlyHoursWerePaidBack(Self.money(loaded), paid: Self.hoursPaidBack(loaded), raw: raw, "no money moved")
        XCTAssertEqual(loaded.company(id)?.status, company["status"].string == "open" ? .open : loaded.company(id)?.status, "the company is still there")
        let notes = loaded.messages.count
        CompanySale.weekly(&loaded, context: FinanceContext(countries: try CountryBook.bundled(), trades: try TradeCatalog.bundled()))
        XCTAssertNil(loaded.rest[StateKey.closedSaleListings], "the notice is given once")
        XCTAssertGreaterThan(loaded.messages.count, notes, "the owner is told the old sale was closed")
        XCTAssertEqual(loaded.cash - Self.hoursPaidBack(loaded), raw["cash"]?.double ?? 0, accuracy: 1)
    }

    func testBusinessColourAndIconAreOptionalKeysThatOldSavesLoadWithoutAndNewOnesKeep() throws {
        let env = try Self.fixture("save_native_v17_cafe")
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        var loaded = try store.load()
        XCTAssertFalse(loaded.companies.isEmpty)
        for c in loaded.companies { XCTAssertTrue(c.value("hue").isNull && c.value("mark").isNull) }
        loaded.companies[0].set("hue", "gold")
        loaded.companies[0].set("mark", "logo.default")
        try store.save(loaded, summary: store.summary(of: loaded, trades: try TradeCatalog.bundled()))
        let file = try Self.written(dir)
        XCTAssertEqual(file["version"]?.int, NativeSaveFormat.currentVersion)
        let again = try store.load()
        XCTAssertEqual(again.companies[0].value("hue").string, "gold")
        XCTAssertEqual(again.companies[0].value("mark").string, "logo.default")
    }

    func testSavesFromBeforeTheFailureRulesAreRefusedAndLeftUntouched() throws {
        let cases: [(String, Int)] = [("save_native_v2_cafe", 2), ("save_native_v4_held_cafe", 4), ("save_native_v6_cafe", 6), ("save_native_v7_cafe", 7), ("save_native_v8_cafe", 8), ("save_native_v9_cafe", 9), ("save_native_v10_cafe", 10), ("save_native_v11_cafe", 11), ("save_native_v12_cafe", 12), ("save_native_v13_cafe", 13), ("save_native_v14_cafe", 14), ("save_native_v15_cafe", 15), ("save_native_v16_cafe", 16), ("save_native_unversioned_barber", NativeSaveFormat.unversioned)]
        for (name, version) in cases {
            let env = try Self.fixture(name)
            let (store, dir) = try Self.store()
            defer { try? FileManager.default.removeItem(at: dir) }
            try Self.place(env, in: dir)
            let before = try Data(contentsOf: dir.appendingPathComponent("current.ledgersave"))
            XCTAssertThrowsError(try store.load(), name) { XCTAssertEqual($0 as? SaveError, .olderThanThisApp(version), name) }
            XCTAssertNil(store.currentSummary(), name)
            XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("current.ledgersave")), before, "\(name): a refused save is not rewritten")
            XCTAssertTrue(store.keepUnreadable(), name)
        }
    }

    func testAnOldSaveIsRefusedWhenItsPreviousCopyIsOldToo() throws {
        let env = try Self.fixture("save_native_v2_cafe")
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.place(env, in: dir)
        try Self.place(env, in: dir, slot: "current.previous")
        XCTAssertThrowsError(try store.load()) { XCTAssertEqual($0 as? SaveError, .olderThanThisApp(2)) }
    }

    func testTextImportRefusesOlderAndNewerStampedSaves() throws {
        let raw = try XCTUnwrap(Self.fixture("save_native_v17_cafe")["state"]?.object)
        func text(stamped version: Int) throws -> String {
            var stamped = raw
            stamped[StateKey.saveVersion] = .number(Double(version))
            return try XCTUnwrap(String(data: JSONEncoder().encode(JSONValue.object(stamped)), encoding: .utf8))
        }
        let state = try LegacyImporter.importText(try text(stamped: NativeSaveFormat.currentVersion))
        Self.assertOnlyHoursWerePaidBack(Self.money(state), paid: Self.hoursPaidBack(state), raw: raw)
        XCTAssertEqual(state.rest[StateKey.saveVersion]?.int, NativeSaveFormat.currentVersion)
        XCTAssertThrowsError(try LegacyImporter.importText(try text(stamped: NativeSaveFormat.baseVersion - 1))) {
            XCTAssertEqual($0 as? SaveError, .olderThanThisApp(NativeSaveFormat.baseVersion - 1))
        }
        XCTAssertThrowsError(try LegacyImporter.importText(try text(stamped: NativeSaveFormat.currentVersion + 1))) {
            XCTAssertEqual($0 as? SaveError, .newerThanThisApp(NativeSaveFormat.currentVersion + 1))
        }
    }

    static func grow(_ s: inout [String: JSONValue]) {
        let week = s["week"]?.int ?? 0
        s[StateKey.weatherEvents] = .object(["ev": .array([
            .object(["cc": "UK", "t": "heat", "f": 1.2, "w0": .number(Double(week - 30)), "end": .number(Double(week - 20))]),
            .object(["cc": "UK", "t": "storm", "f": 0.8, "w0": .number(Double(week - 2)), "end": .number(Double(week + 3))]),
        ]), "prep": .object([:]), "sent": .object([:])])
        s[StateKey.richListAwards] = .object(["won": .array([]), "years": .array((0..<45).map { .object(["y": .number(Double(1990 + $0))]) })])
    }

    static func assertCapped(_ s: [String: JSONValue], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(s[StateKey.weatherEvents]?["ev"].array.map { $0["t"].string }, ["storm"], file: file, line: line)
        XCTAssertEqual(s[StateKey.richListAwards]?["years"].array.count, SaveGrowth.awardYearsKept, file: file, line: line)
        XCTAssertEqual(s[StateKey.richListAwards]?["years"].array.last?["y"].int, 2034, file: file, line: line)
    }

    func testGrowingListsAreCappedOnWriteAndInTheWeeklyTrim() throws {
        let env = try Self.fixture("save_native_v17_cafe")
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
