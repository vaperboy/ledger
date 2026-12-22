import XCTest
import GameCore
import Finance
import Businesses
import Property
@testable import Simulation

final class BuildingWeeklyTests: XCTestCase {
    func testAnOwnedBuildingDecaysAndFullUpkeepKeepsItNearlyAsItWas() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house, condition: 80)
        let tuning = BuildTestSupport.rules(e).property
        let full = BuildingCondition.fullUpkeepWeekly(kind: .house, floors: 1, luxury: 1, tuning: tuning)
        let cash = e.state.cash
        BuildTestSupport.week(&e, count: 4)
        let expected = 80 + 4 * (tuning.condition.restorePerFullUpkeep - tuning.condition.weeklyDecay)
        XCTAssertEqual(try XCTUnwrap(e.state.building(house)).condition, min(expected, 100), accuracy: 0.001)
        XCTAssertEqual(cash - e.state.cash, full * 4, accuracy: 4, "upkeep is paid every week")
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testWithoutCashNoUpkeepIsPaidAndTheBuildingRunsDown() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house, condition: 50)
        e.update { s, _, _ in Ledger.set(&s, to: 0) }
        BuildTestSupport.week(&e, count: 10)
        let tuning = BuildTestSupport.rules(e).property
        XCTAssertEqual(try XCTUnwrap(e.state.building(house)).condition, 50 - 10 * tuning.condition.weeklyDecay, accuracy: 0.001)
        XCTAssertEqual(e.state.cash, 0)
    }

    func testTheValueOfABuildingIsStoredAndFollowsItsCondition() throws {
        var e = try BuildTestSupport.engine()
        let good = BuildTestSupport.addBuilding(&e, kind: .house, condition: 100)
        let poor = BuildTestSupport.addBuilding(&e, kind: .house, condition: 40)
        e.update { s, _, _ in Ledger.set(&s, to: 0) }
        XCTAssertGreaterThan(e.state.buildingValue(good), e.state.buildingValue(poor))
        BuildTestSupport.week(&e)
        let tuning = BuildTestSupport.rules(e).property
        let building = try XCTUnwrap(e.state.building(poor))
        let index = e.state.districtIndex(country: building.plot.country, city: building.plot.city, name: building.plot.district)
        XCTAssertEqual(e.state.buildingValue(poor), BuildingValuation.value(building, districtIndex: index, tuning: tuning).total, accuracy: 1)
    }

    func testNetWorthReadsBuildingsPlotsStockAndMachines() throws {
        var e = try BuildTestSupport.engine()
        let before = e.netWorth.total
        let house = BuildTestSupport.addBuilding(&e, kind: .house)
        let afterHouse = e.netWorth.total
        XCTAssertEqual(afterHouse - before, e.state.buildingValue(house), accuracy: 1)
        let city = BuildTestSupport.cityID(e)
        let cashBefore = e.state.cash
        let plot = try e.buyPlot(cityID: city, district: "Centre", intendedKind: .house).get()
        let plotPrice = cashBefore - e.state.cash
        XCTAssertEqual(e.netWorth.total - afterHouse, e.state.buildingValue(plot) - plotPrice, accuracy: 1)
        let afterPlot = e.netWorth.total
        let cashAtStock = e.state.cash
        _ = e.buyStockFromTown(good: .steel, quantity: 10)
        XCTAssertEqual(e.state.stockValue(), cashAtStock - e.state.cash, accuracy: 1)
        XCTAssertEqual(e.netWorth.total, afterPlot, accuracy: 1, "buying stock at cost changes the mix, not the total")
    }

    func testAFireOrStormRepairsAnUninsuredBuildingAtYourOwnCost() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house, insured: false)
        let hit = try damagingWeek(e, house)
        let cash = e.state.cash
        e.update { s, d, _ in
            s.week = hit.week
            BuildWeek.run(&s, data: d)
        }
        let after = try XCTUnwrap(e.state.building(house))
        let tuning = BuildTestSupport.rules(e).property
        let repair = BuildingValuation.repairCost(try XCTUnwrap(hit.building), damageShare: hit.damage.share)
        XCTAssertEqual(after.condition, 100 - hit.damage.share * tuning.insurance.conditionLossPerDamageShare, accuracy: 0.01)
        XCTAssertEqual(cash - e.state.cash, repair + BuildingCondition.fullUpkeepWeekly(kind: .house, floors: 1, luxury: 1, tuning: tuning), accuracy: 3)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testAnInsuredBuildingGetsTheRepairBackLessTheDeductible() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house, insured: true)
        let hit = try damagingWeek(e, house)
        let cash = e.state.cash
        let value = e.state.buildingValue(house)
        e.update { s, d, _ in
            s.week = hit.week
            BuildWeek.run(&s, data: d)
        }
        e.payOpenClaims()
        let tuning = BuildTestSupport.rules(e).property
        let repair = BuildingValuation.repairCost(try XCTUnwrap(hit.building), damageShare: hit.damage.share)
        let deductible = PropertyInsurance.deductible(value: value, repair: repair, tuning: tuning)
        let upkeep = BuildingCondition.fullUpkeepWeekly(kind: .house, floors: 1, luxury: 1, tuning: tuning)
        XCTAssertEqual(cash - e.state.cash, deductible + upkeep, accuracy: 3, "the owner bears the deductible and the weekly upkeep")
        XCTAssertLessThan(cash - e.state.cash, repair)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testTheInsurancePremiumIsPaidMonthlyOnlyWhileInsured() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house, insured: false)
        var cash = e.state.cash
        BuildTestSupport.month(&e)
        XCTAssertEqual(e.state.cash, cash)
        try e.setInsured(building: house, insured: true).get()
        cash = e.state.cash
        BuildTestSupport.month(&e)
        let tuning = BuildTestSupport.rules(e).property
        XCTAssertEqual(cash - e.state.cash, e.state.buildingValue(house) * tuning.insurance.monthlyPremiumShare, accuracy: 1)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testAnEmptyBuildingDragsItsDistrictDownAndAGoodOneLiftsIt() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        _ = BuildTestSupport.addBuilding(&e, kind: .house, district: "Riverside")
        let start = e.state.districtIndex(country: e.state.homeCountryCode, city: city, name: "Riverside")
        e.update { s, _, _ in s.economy.housing = 1 }
        BuildTestSupport.week(&e, count: 3)
        let tuning = BuildTestSupport.rules(e).property
        let drag = tuning.district.emptyBuildingDrag, boost = tuning.district.goodBuildingBoost
        XCTAssertEqual(e.state.districtIndex(country: e.state.homeCountryCode, city: city, name: "Riverside"), start + 3 * (boost - drag), accuracy: 0.0005)
    }

    func testABuildingOfAClosedBusinessIsEmptyAgainNextWeek() throws {
        var e = try BuildTestSupport.engine()
        let company = ScenarioTests.start(&e, "cafe")
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        try e.assignBusiness(building: farm, businessID: company).get()
        XCTAssertEqual(e.state.businessUsing(farm), company)
        e.update { s, _, _ in if let i = s.companyIndex(company) { s.companies[i].status = .sold } }
        BuildTestSupport.week(&e)
        XCTAssertNil(e.state.businessUsing(farm))
    }

    private func damagingWeek(_ e: GameEngine, _ ref: AssetRef) throws -> (week: Int, damage: PropertyDamage, building: Building?) {
        let building = try XCTUnwrap(e.state.building(ref))
        let seed = e.state.seed
        for week in 2..<20_000 {
            if let damage = PropertyInsurance.weeklyRoll(building, week: week, seed: seed) { return (week, damage, building) }
        }
        XCTFail("no damaging week found")
        throw CocoaError(.fileReadUnknown)
    }
}
