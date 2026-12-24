import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class EnergyPageReadTests: XCTestCase {
    private func engine(trade: String, weeks: Int) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 777)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 500_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6 + 3_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        for _ in 0..<(weeks * 7) { e.nextDay() }
        return (e, id)
    }

    func testPowerPriceFollowsTheHedge() {
        let spot = EnergyModel.powerPrice(hedge: 0, economyPower: 1.2, inflationIndex: 1)
        let fixed = EnergyModel.powerPrice(hedge: 2, economyPower: 1.2, inflationIndex: 1)
        XCTAssertEqual(spot, 780, accuracy: 0.001)
        XCTAssertEqual(fixed, 780 * 0.1 + 650 * 0.95 * 0.9, accuracy: 0.001)
    }

    func testPriceHistoryIsKeptEveryWeek() throws {
        let (e, _) = try engine(trade: "power", weeks: 4)
        XCTAssertGreaterThanOrEqual(e.energyPriceHistory("power").count, 2)
        XCTAssertEqual(e.energyPriceHistory("power").last, e.state.economy.power)
        XCTAssertGreaterThanOrEqual(e.energyPriceHistory("oil").count, 2)
    }

    func testExplorationOddsFollowTheStrategy() throws {
        var (e, id) = try engine(trade: "oilgas", weeks: 0)
        XCTAssertEqual(e.explorationOdds(companyID: id), 0.2)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var k = s.companies[i].value(CompanyKey.knobs)
            k["risk"] = 2
            s.companies[i].set(CompanyKey.knobs, k)
        }
        XCTAssertEqual(e.explorationOdds(companyID: id), 0.28)
    }

    func testAFieldRunsOut() throws {
        let weeks = try XCTUnwrap(EnergyModel.weeksUntilDepleted(reserves: 2000, initialRate: 2000 * 0.0034, age: 0, plateau: 0))
        XCTAssertGreaterThan(weeks, 52)
        XCTAssertLessThan(weeks, 5200)
        XCTAssertNil(EnergyModel.weeksUntilDepleted(reserves: 2000, initialRate: 0, age: 0, plateau: 0))
    }

    func testAProducingStakeShowsYearsLeft() throws {
        var (e, id) = try engine(trade: "oilgas", weeks: 0)
        XCTAssertEqual(e.buyOilStake(companyID: id, thousandBarrels: 2000), .ok)
        let field = try XCTUnwrap(e.oilFields(companyID: id).last)
        XCTAssertNotNil(field.weeksLeft)
    }

    func testRipeningTimeFallsAsFishGrow() throws {
        let small = try XCTUnwrap(SalmonModel.weeksToRipe(kilos: 0.1, age: 0, growWeeks: 78, growthQuality: 1, week: 0))
        let big = try XCTUnwrap(SalmonModel.weeksToRipe(kilos: 4, age: 60, growWeeks: 78, growthQuality: 1, week: 0))
        XCTAssertLessThan(big, small)
        XCTAssertEqual(SalmonModel.weeksToRipe(kilos: 5.1, age: 80, growWeeks: 78, growthQuality: 1, week: 0), 0)
    }

    func testPensCarryTheirHarvestAndStockingCost() throws {
        let (e, id) = try engine(trade: "salmon", weeks: 6)
        let pens = e.salmonCohorts(companyID: id)
        XCTAssertFalse(pens.isEmpty)
        XCTAssertEqual(e.salmonWeeksToRipe(companyID: id).count, pens.count)
        XCTAssertEqual(pens[0].harvestTonnes, pens[0].fish * pens[0].kilosEach * 0.88 / 1000, accuracy: 0.001)
        XCTAssertGreaterThan(e.salmonStockingCost(companyID: id), 0)
        XCTAssertGreaterThan(e.companyProfitTax(companyID: id), 0)
    }
}
