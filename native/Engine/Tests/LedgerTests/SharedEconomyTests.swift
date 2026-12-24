import XCTest
import GameCore
import Countries
import Employees
@testable import Businesses
@testable import Simulation

final class SharedEconomyTests: XCTestCase {
    private func game() throws -> GameEngine { try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7) }

    private func board(_ rows: [[String: JSONValue]]) -> WorldEconomyBoard {
        WorldEconomyBoard(json: .object(["countries": .array(rows.map { .object($0) })]))
    }

    private func row(_ code: String, phase: String = "steady", next: String? = nil, demand: Double = 1, rate: Double = 0.04, fx: Double = 1, wage: Double = 1) -> [String: JSONValue] {
        var o: [String: JSONValue] = ["country": .string(code), "phase": .string(phase), "stepsLeft": 10, "demand": .number(demand), "inflation": 0.03,
                                      "policyRate": .number(rate), "fx": .number(fx), "wageIndex": .number(wage), "fuel": 1.2]
        if let next { o["nextPhase"] = .string(next) }
        return o
    }

    func testSharedValuesReplaceTheDiceForGood() throws {
        var e = try game()
        e.useSharedEconomy(board([row("UK", phase: "slowdown", demand: 0.95, rate: 0.05), row("NO", fx: 1.05)]))
        XCTAssertEqual(e.state.economy.demand, 0.95, accuracy: 1e-9)
        XCTAssertEqual(e.state.economy.policyRate, 0.05, accuracy: 1e-9)
        XCTAssertEqual(e.state.economy.phase, "slowdown")
        XCTAssertEqual(e.state.exchangeRatesValue["NO"] ?? 1, 1.05, accuracy: 1e-9)
        for _ in 0..<(30 * 7) { e.nextDay() }
        XCTAssertEqual(e.state.economy.demand, 0.95, accuracy: 1e-9)
        XCTAssertEqual(e.state.economy.policyRate, 0.05, accuracy: 1e-9)
        XCTAssertEqual(e.state.economy.inflation, 0.03, accuracy: 1e-9)
        XCTAssertEqual(e.state.economy.phase, "slowdown")
        XCTAssertEqual(e.state.economy.fuel, 1.2, accuracy: 1e-9)
        XCTAssertEqual(e.state.exchangeRatesValue["NO"] ?? 1, 1.05, accuracy: 1e-9)
    }

    func testOldServerAndFirstStartAreNeutralAndKeepTheLastValue() throws {
        var e = try game()
        e.update { s, _, _ in s.economy.phase = "recession"; s.economy.demand = 0.9 }
        e.useSharedEconomy(nil)
        XCTAssertEqual(e.state.economy.demand, 1)
        XCTAssertEqual(e.state.economy.phase, "steady")
        e.useSharedEconomy(board([row("UK", demand: 0.93)]))
        e.useSharedEconomy(nil)
        XCTAssertEqual(e.state.economy.demand, 0.93, accuracy: 1e-9)
        e.useSharedEconomy(board([["country": "UK"], ["country": "XX", "demand": 0.1], ["demand": 3]]))
        XCTAssertEqual(e.state.economy.demand, 1, accuracy: 1e-9)
    }

    func testWildValuesAreHeldInsideTheLimits() throws {
        var e = try game()
        e.useSharedEconomy(board([row("UK", demand: 0.01, rate: 9, wage: 50)]))
        XCTAssertEqual(e.state.economy.demand, 0.85, accuracy: 1e-9)
        XCTAssertEqual(e.state.economy.policyRate, 0.2, accuracy: 1e-9)
        XCTAssertEqual(SharedEconomy.wageIndex(e.state, countryCode: "UK"), 1.08, accuracy: 1e-9)
    }

    func testARecessionIsAnnouncedBeforeItStarts() throws {
        var e = try game()
        e.useSharedEconomy(board([row("UK", phase: "slowdown", demand: 0.95)]))
        e.useSharedEconomy(board([row("UK", phase: "slowdown", next: "recession", demand: 0.95)]))
        XCTAssertTrue(e.state.messages.contains { ($0.title + $0.body).contains("recession is expected") })
    }

    func testScarceWorkersCostMore() throws {
        var e = try game()
        e.useSharedEconomy(board([row("UK")]))
        let calm = Wages.market(role: "cashier", company: nil, state: e.state, data: e.data)
        e.useSharedEconomy(board([row("UK", wage: 1.08)]))
        XCTAssertGreaterThan(Wages.market(role: "cashier", company: nil, state: e.state, data: e.data), calm)
    }

    func testOldSavesLoadWithAndWithoutSharedValues() throws {
        var e = try game()
        let plain = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertFalse(SharedEconomy.isShared(plain))
        e.useSharedEconomy(board([row("UK", demand: 0.93)]))
        let again = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertEqual(SharedEconomy.country(again, "UK")?.demand, 0.93)
        XCTAssertEqual(SharedEconomy.demand(again, countryCode: "NO"), again.economy.demand)
    }
}

final class SharedEconomyWordsTests: XCTestCase {
    private func economy(_ extra: [String: JSONValue]) throws -> CountryEconomy {
        var o: [String: JSONValue] = ["country": "UK"]
        o.merge(extra) { _, new in new }
        return try XCTUnwrap(CountryEconomy(json: .object(o)))
    }

    func testEveryReasonComesFromTheData() throws {
        let quiet = try economy([:])
        XCTAssertEqual(quiet.reasons, [])
        XCTAssertNil(quiet.warning)
        XCTAssertNil(quiet.salesLine(sensitivity: 0.9))
        let hard = try economy(["phase": "slowdown", "nextPhase": "recession", "stepsLeft": 4, "demand": 0.93, "policyRate": 0.0525, "previousRate": 0.05])
        XCTAssertEqual(hard.headline, "Slowing down")
        XCTAssertNotNil(hard.warning)
        XCTAssertEqual(hard.reasons.count, 1)
        XCTAssertTrue(hard.salesLine(sensitivity: 0.9)?.hasSuffix("less") == true)
        let move = CountryEconomy.Move(good: "flour", change: 0.1, reason: "input_dearer", input: "grain")
        XCTAssertEqual(move.line { $0.capitalized }, "Grain costs more")
        XCTAssertNil(CountryEconomy.Move(good: "flour", change: 0.1, reason: "", input: "").line { $0 })
    }
}

final class FirstNewsSeasonTests: XCTestCase {
    func testAGameStartedInOctoberDoesNotMentionANewYear() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        XCTAssertEqual(GameCalendar.month(week: e.state.week), 9)
        let words = e.state.messages.map { $0.title + " " + $0.body }
        XCTAssertTrue(words.contains { $0.contains("policy rate unchanged at") })
        XCTAssertFalse(words.contains { $0.contains("New year") })
    }
}

final class SharedEconomyTimeWordsTests: XCTestCase {
    func testEveryTimeLineSaysRealDays() {
        XCTAssertEqual(SharedEconomy.realTime(12), "about 12 days, real time")
        XCTAssertEqual(SharedEconomy.realTime(0), "about 1 day, real time")
        let country = CountryEconomy(json: .object(["country": "UK", "phase": "slowdown", "nextPhase": "recession", "stepsLeft": 12,
                                                    "events": .array([.object(["kind": "drought", "goods": .array([]), "supply": 0.7, "startsIn": 3, "stepsLeft": 9])])]))
        XCTAssertEqual(country?.warning, "A recession is likely in about 12 days, real time. Keep some cash ready.")
        XCTAssertEqual(country?.events.first?.timing, "Starts in about 3 days, real time")
    }
}
