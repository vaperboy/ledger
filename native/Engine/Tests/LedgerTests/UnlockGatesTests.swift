import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class UnlockGatesTests: XCTestCase {
    static func fresh() throws -> GameEngine { try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5) }

    static func doneUpTo(_ e: inout GameEngine, _ n: Int) {
        e.update { s, _, _ in
            var d = JSONValue.object([:])
            for k in 0..<n { d["M\(k + 1)"] = .object(["w": .number(Double(s.week))]) }
            s.rest["ldr"] = .object(["done": d])
        }
    }

    func vis(_ e: GameEngine, _ g: Gate) -> GateVisibility { Gates.visibility(g, e.state, data: e.data) }

    func testNewGameOpensTheCoreAndLocksTheRest() throws {
        let e = try Self.fresh()
        XCTAssertTrue(Gates.ladderOn(e.state))
        for g in Gate.allCases { XCTAssertEqual(vis(e, g) == .open, g.feature.map(FeatureUnlocks.opensAtStart) ?? true, g.rawValue) }
    }

    func testOldSaveWithoutLadderGatesNothing() throws {
        var e = try Self.fresh()
        e.update { s, _, _ in s.rest["ldr"] = nil }
        for g in Gate.allCases { XCTAssertEqual(vis(e, g), .open, g.rawValue) }
    }

    func testGoalsAndWeeksNoLongerOpenAnything() throws {
        var e = try Self.fresh()
        Self.doneUpTo(&e, 9)
        e.update { s, _, _ in s.week = 60 }
        XCTAssertNotEqual(vis(e, .newCompany), .open)
        XCTAssertNotEqual(vis(e, .luxury), .open)
    }

    func testOwnerHoursAreCappedForTheFirstQuarter() throws {
        var e = try Self.fresh()
        e.update { s, _, _ in s.week = 1 }
        XCTAssertEqual(vis(e, .hiring), .open, "hiring is part of the core game")
        XCTAssertEqual(Gates.ownerHoursCap(e.state), 45)
        e.update { s, _, _ in s.week = 13 }
        XCTAssertEqual(Gates.ownerHoursCap(e.state), OwnerHours.weeklyCap)
    }

    func testFirstYearKeysAreInBalanceJson() throws {
        let f = try Balance.bundled().firstYear
        XCTAssertEqual(f.demandMult, [1.25, 1.15, 1.05, 1.0])
        XCTAssertFalse(f.competitionAuthorityEnabled)
        XCTAssertEqual(f.demandMultiplier(week: 0), 1.25)
        XCTAssertEqual(f.demandMultiplier(week: 13), 1.15)
        XCTAssertEqual(f.demandMultiplier(week: 30), 1.05)
        XCTAssertEqual(f.demandMultiplier(week: 51), 1.0)
        XCTAssertEqual(f.demandMultiplier(week: 52), 1.0)
    }

    func testFirstYearDemandIsHigherEarlyOnAndTheAuthorityWaitsForAYear() throws {
        var e = try ScenarioTests.engine(ladder: true)
        let id = ScenarioTests.start(&e, "cafe")
        let f = e.data.balance.firstYear
        XCTAssertFalse(f.competitionAuthorityActive(e.state))
        e.update { s, _, _ in s.week = 52 }
        XCTAssertTrue(f.competitionAuthorityActive(e.state))
        e.update { s, _, _ in s.week = 0 }
        let w = World(state: e.state, data: e.data)
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        let early = DemandModel.compute(co, bd, w)
        XCTAssertEqual(early.parts.first { $0.name == "firstYear" }?.value, 1.25)
    }

    func testAnAccountFarInTheRedInTheFirstWeeksStartsTheGraceAndEndsInBankruptcy() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        UnlocksTests.opened(&e, id, weeksAgo: 0)
        e.update { s, _, _ in Ledger.set(&s, to: -5_000_000_000) }
        for _ in 0..<(7 * 12) { e.nextDay() }
        XCTAssertTrue(e.state.isGameOver || e.state.company(id)?.status == .bust)
    }
}
