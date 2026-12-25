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

    private func setCohort(_ e: inout GameEngine, _ id: Int, kg: Double, lice: Double, out: Int? = nil) {
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var fm = s.companies[i].value(CompanyKey.tradeModel)
            var pen: [String: JSONValue] = ["n": 500000, "kg": .number(kg), "age": 60, "dead": 0, "illx": .number(lice), "cost": 1000000]
            if let out { pen["out"] = .number(Double(out)) }
            fm["coh"] = .array([.object(pen)])
            s.companies[i].set(CompanyKey.tradeModel, fm)
        }
    }

    func testLiceRiseWithSummerAndDensityAndSlowGrowth() {
        let lice = SpecialRules.values.lice
        XCTAssertGreaterThan(lice.target(month: 7, density: 1), lice.target(month: 1, density: 1))
        XCTAssertGreaterThan(lice.target(month: 7, density: 1.2), lice.target(month: 7, density: 0.8))
        var clean = SalmonModel.Cohort(n: 1000, kg: 1, age: 20, dead: 0, illness: 0)
        var lousy = SalmonModel.Cohort(n: 1000, kg: 1, age: 20, dead: 0, illness: 0.2)
        _ = SalmonModel.growWeek(&clean, growWeeks: 78, growthQuality: 1, illness: 1, feedChange: 0, month: 7, diseaseHit: false, lice: lice, density: 1)
        _ = SalmonModel.growWeek(&lousy, growWeeks: 78, growthQuality: 1, illness: 1, feedChange: 0, month: 7, diseaseHit: false, lice: lice, density: 1)
        XCTAssertLessThan(lousy.kg, clean.kg)
        XCTAssertLessThan(lousy.n, clean.n)
        XCTAssertGreaterThan(clean.illness, 0)
    }

    func testTreatingAPenCostsMoneyRestsItAndLowersLice() throws {
        var (e, id) = try engine(trade: "salmon", weeks: 0)
        setCohort(&e, id, kg: 2, lice: 0.2)
        let cash = e.state.cash
        let cost = e.liceTreatmentCost(companyID: id, pen: 0)
        XCTAssertEqual(e.treatPen(companyID: id, pen: 0), .done(cost))
        XCTAssertEqual(e.state.cash, cash - cost, accuracy: 1)
        let pen = e.salmonCohorts(companyID: id)[0]
        XCTAssertLessThan(pen.illness, 0.05)
        XCTAssertEqual(pen.weeksOut, SpecialRules.values.lice.treatmentWeeks)
        XCTAssertEqual(e.treatPen(companyID: id, pen: 0), .resting)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testARipePenCanBeSoldAtOnce() throws {
        var (e, id) = try engine(trade: "salmon", weeks: 0)
        setCohort(&e, id, kg: 2, lice: 0)
        XCTAssertEqual(e.sellPen(companyID: id, pen: 0), .notRipe)
        setCohort(&e, id, kg: 5.2, lice: 0)
        let cash = e.state.cash
        let expected = (500000 * 5.2 * 0.88 / 1000 * 1000 * e.salmonPricePerKilo()).rounded()
        XCTAssertEqual(e.sellPen(companyID: id, pen: 0), .done(expected))
        XCTAssertEqual(e.state.cash, cash + expected, accuracy: 1)
        XCTAssertTrue(e.salmonCohorts(companyID: id).isEmpty)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAnOldPenWithoutTheNewFieldsStillLoads() throws {
        var (e, id) = try engine(trade: "salmon", weeks: 0)
        setCohort(&e, id, kg: 2, lice: 0)
        XCTAssertEqual(e.salmonCohorts(companyID: id)[0].weeksOut, 0)
    }

    func testAStakeIsAShareOfAField() throws {
        var (e, id) = try engine(trade: "oilgas", weeks: 0)
        XCTAssertEqual(e.buyOilStake(companyID: id, thousandBarrels: 2000), .ok)
        let field = try XCTUnwrap(e.oilFields(companyID: id).last)
        XCTAssertTrue(SpecialRules.values.stakeShares.contains(try XCTUnwrap(field.share)))
        XCTAssertGreaterThan(field.barrelsNextYear, 0)
        XCTAssertGreaterThan(e.oilFieldMoneyNextYear(companyID: id, barrels: field.barrelsNextYear), 0)
    }

    func testOilProfitPaysThePetroleumTax() throws {
        var (e, id) = try engine(trade: "oilgas", weeks: 0)
        XCTAssertEqual(e.oilTaxRate(companyID: id), 0.78, accuracy: 0.0001)
        e.update { s, data, _ in
            guard let i = s.companyIndex(id) else { return }
            Payments.book(&s, companyID: id, category: "rev", amount: 100_000_000)
            let before = TaxBills.record(s).accrued
            let extra = PetroleumTax.extraRate(s, s.companies[i], data: data)
            let profit = PeriodTotals.profit(s.companies[i].activity.month)
            MonthEnd.closeMonth(&s, companyIndex: i, data: data)
            XCTAssertEqual(TaxBills.record(s).accrued - before, (profit * extra).rounded(), accuracy: 2_000_000)
            XCTAssertGreaterThan(TaxBills.record(s).accrued, before)
        }
    }

    func testAFixedPriceRunsForAYearThenEnds() throws {
        var (e, id) = try engine(trade: "power", weeks: 30)
        XCTAssertEqual(e.state.company(id)?.status, .open)
        let outcome = e.changeKnob(companyID: id, knob: "hedge", option: 2)
        guard case .done = outcome else { return XCTFail("\(outcome)") }
        for _ in 0..<7 { e.nextDay() }
        let left = try XCTUnwrap(e.powerFixedWeeksLeft(companyID: id))
        XCTAssertLessThanOrEqual(left, 52)
        XCTAssertGreaterThan(left, 45)
        if case .done = e.changeKnob(companyID: id, knob: "hedge", option: 0) { XCTFail("a fixed price cannot be left early") }
        for _ in 0..<(53 * 7) { e.nextDay() }
        XCTAssertNil(e.powerFixedWeeksLeft(companyID: id))
        XCTAssertEqual(e.state.company(id)?.value(CompanyKey.knobs)["hedge"].int, 0)
    }

    func testNorwayPaysTheExplorationRefund() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: 777)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 5_000_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "oilgas", cityID: s.player.cityID, data: data, context: ctx) { id = i }
        }
        XCTAssertNotEqual(id, 0)
        e.update { s, data, _ in
            guard let i = s.companyIndex(id) else { return }
            var fm = s.companies[i].value(CompanyKey.tradeModel)
            fm["expl"] = 300_000_000
            s.companies[i].set(CompanyKey.tradeModel, fm)
            s.week = 52
            let cash = s.cash
            EnergyModel.weeklyAfter(&s, data: data)
            XCTAssertEqual(s.cash - cash, 300_000_000 * (0.78 - 0.22), accuracy: 1)
        }
    }

    func testRefundedExplorationIsNotDeductedASecondTime() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: 777)
        var id = 0
        e.update { s, data, ctx in
            if case .success(let i) = CompanySetup.create(&s, tradeID: "oilgas", cityID: s.player.cityID, data: data, context: ctx) { id = i }
        }
        e.update { s, data, _ in
            guard let i = s.companyIndex(id) else { return }
            Payments.book(&s, companyID: id, category: "rev", amount: 900_000_000)
            Payments.book(&s, companyID: id, category: "oth", amount: 300_000_000)
            var fm = s.companies[i].value(CompanyKey.tradeModel)
            fm["explM"] = 300_000_000
            s.companies[i].set(CompanyKey.tradeModel, fm)
            let base = PeriodTotals.profit(s.companies[i].activity.month) + 300_000_000
            let rate = PetroleumTax.extraRate(s, s.companies[i], data: data)
            let before = TaxBills.record(s).accrued
            MonthEnd.closeMonth(&s, companyIndex: i, data: data)
            XCTAssertEqual(TaxBills.record(s).accrued - before, (base * rate).rounded(), accuracy: 1)
        }
    }

    func testBalancePassStakePriceStillPaysAfterPetroleumTax() {
        let price = SpecialRules.values.stakePricePerBarrel
        let margin = EnergyModel.oilPrice(contracts: false, economyOil: 1, inflationIndex: 1) - EnergyModel.liftingCost(materials: 1, inflationIndex: 1)
        let kept = margin - 0.78 * (margin - price)
        XCTAssertGreaterThan(kept / price, 1.8, "at 190 a barrel only 1.45 times the price came back after a 78% tax, before wages")
    }
}
