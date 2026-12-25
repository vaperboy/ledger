import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class StoreGrowthTests: XCTestCase {
    private func cafe(level: Int = 6) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(level)) }
        for _ in 0..<2 { ScenarioTests.hire(&e, id, role: "barista") }
        ScenarioTests.play(&e, days: 28)
        e.update { s, _, _ in
            if s.rest["ldr"] == nil { PlayerGoals.startLadder(&s) }
            s.rest["lvl"] = .object(["xp": .number(Double(PlayerLevel.threshold(level))), "seen": .array([])])
        }
        return (e, id)
    }

    private func setCash(_ e: inout GameEngine, _ amount: Double) {
        e.update { s, _, _ in Ledger.move(&s, amount - s.cash, why: "Test funds") }
    }

    private func setWeek(_ e: inout GameEngine, _ id: Int, units: Double, demand: Double, capacity: Double) {
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set("lastW", .object(["units": .number(units), "rev": 0, "cogs": 0, "D": .number(demand), "cap": .number(capacity), "util": .number(units / capacity)]))
        }
    }

    private func balanced(_ e: GameEngine, _ line: UInt = #line) {
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))", line: line)
    }

    func testTheSigningCostIsWhatSigningCharges() throws {
        var (e, id) = try cafe()
        setCash(&e, 5_000_000)
        for choices in [StorePlans.Choices(), StorePlans.Choices(pace: .quick), StorePlans.Choices(buyMachines: false, hireTeam: false)] {
            var trial = e
            let site = try XCTUnwrap(trial.storeSites(companyID: id).first)
            let said = try XCTUnwrap(trial.storeSigningCost(companyID: id, site: site, choices: choices))
            let before = trial.state.cash
            XCTAssertEqual(trial.openStore(companyID: id, site: site, choices: choices), .ok)
            XCTAssertEqual(before - trial.state.cash, said, accuracy: 0.5)
            balanced(trial)
        }
        XCTAssertEqual(e.state.cash, 5_000_000, accuracy: 0.5, "working out a price spends nothing")
    }

    func testTheMoneyTickCountsTheFullPriceOfTheCheapestPlace() throws {
        var (e, id) = try cafe()
        setCash(&e, 5_000_000)
        let cost = try XCTUnwrap(try XCTUnwrap(e.storeNeed(companyID: id)).openCost)
        XCTAssertGreaterThan(cost, 0)
        setCash(&e, cost - 1)
        let short = try XCTUnwrap(e.storeNeed(companyID: id))
        XCTAssertFalse(short.canPay(growingThisOne: false), "some cash is not enough cash")
        setCash(&e, cost + 1)
        XCTAssertTrue(try XCTUnwrap(e.storeNeed(companyID: id)).canPay(growingThisOne: false))
        let sites = e.storeSites(companyID: id)
        let cheapest = try XCTUnwrap(sites.min { $0.terms.deposit + $0.terms.fitOut < $1.terms.deposit + $1.terms.fitOut })
        XCTAssertEqual(e.openStore(companyID: id, site: cheapest, choices: StorePlans.Choices()), .ok)
        XCTAssertGreaterThanOrEqual(e.state.cash, -0.5)
        balanced(e)
    }

    func testReadyToGrowNeedsAFullShopMoneyAndTheLevel() throws {
        var (e, id) = try cafe()
        setCash(&e, 5_000_000)
        setWeek(&e, id, units: 100, demand: 170, capacity: 100)
        let ready = try XCTUnwrap(e.readyToGrow(companyID: id))
        XCTAssertEqual(ready.turnedAwayPerDay, 10)
        XCTAssertGreaterThanOrEqual(e.state.cash, ready.cost)

        var poor = e
        setCash(&poor, ready.cost - 100)
        XCTAssertNil(poor.readyToGrow(companyID: id), "not offered without the money")

        var quiet = e
        setWeek(&quiet, id, units: 60, demand: 60, capacity: 100)
        XCTAssertNil(quiet.readyToGrow(companyID: id), "not offered when nobody is turned away")

        var empty = e
        setWeek(&empty, id, units: 40, demand: 170, capacity: 100)
        XCTAssertNil(empty.readyToGrow(companyID: id), "a shop with room to serve more does not need a second one")

        var young = try cafe(level: 5)
        setCash(&young.0, 5_000_000)
        setWeek(&young.0, young.1, units: 100, demand: 170, capacity: 100)
        XCTAssertNil(young.0.readyToGrow(companyID: young.1), "locked below level 6")
    }

    func testNotOfferedWhileTheSecondPlaceIsBeingFittedOut() throws {
        var (e, id) = try cafe()
        setCash(&e, 5_000_000)
        let site = try XCTUnwrap(e.storeSites(companyID: id).first)
        XCTAssertEqual(e.openStore(companyID: id, site: site, choices: StorePlans.Choices()), .ok)
        setWeek(&e, id, units: 100, demand: 170, capacity: 100)
        XCTAssertNil(e.readyToGrow(companyID: id))
    }
}
