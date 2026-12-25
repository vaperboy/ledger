import XCTest
import GameCore
import Businesses
import Finance
import Property
import Production
@testable import Simulation

final class ProductionLineTests: XCTestCase {
    func testALineNeedsAFactoryOrFarmThatABusinessUses() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house)
        XCTAssertEqual(e.startProductionLine(building: house, recipeID: "extract-grain").failure, .notAProductionBuilding)
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        XCTAssertEqual(e.startProductionLine(building: farm, recipeID: "extract-grain").failure, .needsBusiness)
        let company = ScenarioTests.start(&e, "cafe")
        try e.assignBusiness(building: farm, businessID: company).get()
        XCTAssertEqual(e.startProductionLine(building: farm, recipeID: "no-such-recipe").failure, .unknownRecipe)
        let factory = BuildTestSupport.addBuilding(&e, kind: .factory)
        try e.assignBusiness(building: factory, businessID: company).get()
        XCTAssertEqual(e.startProductionLine(building: factory, recipeID: "extract-grain").failure, .notAllowedHere)
        XCTAssertNotNil(try? e.startProductionLine(building: factory, recipeID: "mill-flour").get())
        XCTAssertNotNil(try? e.startProductionLine(building: farm, recipeID: "extract-grain").get())
        XCTAssertEqual(e.startProductionLine(building: AssetRef(kind: .building, id: 9), recipeID: "mill-flour").failure, .buildingNotOwned)
    }

    func testMachinesCostTheirPriceAndCountInNetWorthAtTheirCondition() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let line = try e.startProductionLine(building: setup.farm, recipeID: "extract-grain").get()
        let price = BuildTestSupport.rules(e).production.machineSpec(.harvester)!.purchasePrice
        let cash = e.state.cash
        let worth = e.netWorth.total
        let refs = try e.buyProductionMachine(line: line, kind: .harvester, count: 2).get()
        XCTAssertEqual(refs.count, 2)
        XCTAssertEqual(cash - e.state.cash, price * 2, accuracy: 2)
        XCTAssertEqual(e.state.machineCount(inLine: line), 2)
        XCTAssertEqual(e.netWorth.total - worth, 0, accuracy: 2, "paid at price, worth the price when new")
        e.update { s, _, _ in
            s.setBuildingDetail(refs[0], ProductionMachineDetail.condition, .number(0.5))
            s.setBuildingDetail(refs[0], ProductionMachineDetail.value, .number(price * 0.5))
        }
        XCTAssertEqual(worth - e.netWorth.total, price * 0.5, accuracy: 2)
        XCTAssertEqual(e.buyProductionMachine(line: 99_999, kind: .mill).failure, .lineNotFound)
        e.update { s, _, _ in Ledger.set(&s, to: 5) }
        XCTAssertEqual(e.buyProductionMachine(line: line, kind: .harvester).failure, .notEnoughCash)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testTheWeeklyRunMatchesTheProductionRulesOnWhatTheHoldingsContain() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let line = try ProductionTestSupport.runLine(&e, recipe: "extract-grain", in: setup.farm, machine: .harvester, workers: 2, company: setup.company)
        let rules = BuildTestSupport.rules(e)
        let building = try XCTUnwrap(e.state.building(setup.farm))
        var during = e.state
        during.week = 1
        let weather = FieldRules.weather(during, countryCode: during.homeCountryCode, data: e.data).factor
        let expected = ProductionRun.week(
            line: ProductionLine(id: line, building: setup.farm, machines: e.state.machines(inLine: line), workers: e.state.workers(inLine: line, business: setup.company, wagePerHourBasis: rules.production.workerHoursPerWeek), recipeID: "extract-grain"),
            warehouse: e.state.warehouse(of: building, tuning: rules.property), week: 1, catalogue: rules.production, yieldBoost: weather)
        XCTAssertGreaterThan(expected.batches, 0)
        let cash = e.state.cash
        BuildTestSupport.week(&e)
        let afterSpoilage = expected.warehouse.spoiling(week: 1, catalogue: rules.production).warehouse
        XCTAssertEqual(e.state.stock(of: GoodID(rawValue: "grain"), in: setup.farm), afterSpoilage.quantity(of: GoodID(rawValue: "grain")), accuracy: 0.001)
        let record = try XCTUnwrap(e.state.productionLine(line))
        XCTAssertEqual(record.lastBatches, expected.batches)
        XCTAssertEqual(record.lastLimit, expected.limit)
        XCTAssertLessThan(try XCTUnwrap(e.state.machineCondition(e.state.machineRecords(inLine: line)[0].ref.id)), 1)
        XCTAssertGreaterThan(e.state.stockValue(), 0)
        XCTAssertEqual(cash - e.state.cash, BuildingCondition.fullUpkeepWeekly(kind: .farm, floors: 1, luxury: 1, tuning: rules.property), accuracy: 2, "production itself moves no cash: wages run on the business payroll")
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testAFarmYieldsMoreInAutumnThanInSpring() throws {
        var weather: [Int: Double] = [:]
        func harvest(week: Int) throws -> Double {
            var e = try BuildTestSupport.engine()
            let setup = try ProductionTestSupport.setup(&e)
            _ = try ProductionTestSupport.runLine(&e, recipe: "extract-grain", in: setup.farm, machine: .harvester, workers: 2, company: setup.company)
            e.update { s, d, _ in
                s.week = week
                weather[week] = FieldRules.weather(s, countryCode: s.homeCountryCode, data: d).factor
                BuildWeek.run(&s, data: d)
            }
            return ProductionTestSupport.stock(e, "grain", in: setup.farm)
        }
        let spring = try harvest(week: 3), autumn = try harvest(week: 30)
        XCTAssertEqual(ProductionSeason(week: 3), .spring)
        XCTAssertEqual(ProductionSeason(week: 30), .autumn)
        XCTAssertEqual(autumn / spring, 2.4 / 0.4 * (try XCTUnwrap(weather[30])) / (try XCTUnwrap(weather[3])), accuracy: 0.01)
    }

    func testALineWithoutMachinesOrWithTooFewWorkersStandsStill() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let line = try e.startProductionLine(building: setup.farm, recipeID: "extract-grain").get()
        BuildTestSupport.week(&e)
        XCTAssertEqual(e.state.productionLine(line)?.lastLimit, .noMachines)
        _ = try e.buyProductionMachine(line: line, kind: .harvester).get()
        let one = ProductionTestSupport.hireWorkers(&e, company: setup.company, count: 1)
        try e.assignProductionWorker(line: line, personID: one[0]).get()
        BuildTestSupport.week(&e)
        XCTAssertEqual(e.state.productionLine(line)?.lastLimit, .noWorkers)
        XCTAssertEqual(ProductionTestSupport.stock(e, "grain", in: setup.farm), 0)
        XCTAssertEqual(e.assignProductionWorker(line: line, personID: 1_234_567).failure, .workerNotFound)
        let second = ProductionTestSupport.hireWorkers(&e, company: setup.company, count: 1)
        try e.assignProductionWorker(line: line, personID: second[0]).get()
        BuildTestSupport.week(&e)
        XCTAssertGreaterThan(ProductionTestSupport.stock(e, "grain", in: setup.farm), 0)
        try e.assignProductionWorker(line: line, personID: second[0], assigned: false).get()
        let before = ProductionTestSupport.stock(e, "grain", in: setup.farm)
        BuildTestSupport.week(&e)
        XCTAssertLessThan(ProductionTestSupport.stock(e, "grain", in: setup.farm), before, "nothing new, only the small spoilage")
    }

    func testTheBreadChainRunsGrainToFlourToBreadInOneWeekOnOneFarm() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        for recipe in BuildTestSupport.rules(e).production.chain("bread") {
            _ = try ProductionTestSupport.runLine(&e, recipe: recipe.id, in: setup.farm, machine: recipe.machine, workers: recipe.workers, company: setup.company)
        }
        BuildTestSupport.week(&e)
        XCTAssertGreaterThan(ProductionTestSupport.stock(e, "grain", in: setup.farm), 0, "the farm grows more than the mill takes")
        XCTAssertGreaterThan(ProductionTestSupport.stock(e, "flour", in: setup.farm), 0)
        XCTAssertGreaterThan(ProductionTestSupport.stock(e, "bread", in: setup.farm), 0)
        XCTAssertEqual(e.state.productionLines.count, 3)
        XCTAssertTrue(e.state.productionLines.allSatisfy { $0.lastBatches > 0 })
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testOutputCostsCarryTheInputsOfTheStepsBefore() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        _ = try e.placeStock(good: GoodID(rawValue: "flour"), quantity: 5000, building: setup.farm).get()
        _ = try ProductionTestSupport.runLine(&e, recipe: "bake-bread", in: setup.farm, machine: .oven, workers: 3, company: setup.company)
        BuildTestSupport.week(&e)
        let bread = e.state.stockLots(in: setup.farm).filter { $0.good == GoodID(rawValue: "bread") }
        XCTAssertFalse(bread.isEmpty)
        let flourPrice = BuildTestSupport.rules(e).production.good(GoodID(rawValue: "flour"))!.basePrice
        XCTAssertGreaterThan(bread[0].unitCost, flourPrice * 1000 / 1600 * 0.99, "bread costs at least its flour")
    }
}

final class ProductionWorkerLeavesTests: XCTestCase {
    func testWhenAWorkerLeavesTheLineKeepsRunningWithFewerAndThePlayerGetsANotice() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let line = try ProductionTestSupport.runLine(&e, recipe: "extract-grain", in: setup.farm, machine: .harvester, workers: 4, company: setup.company)
        BuildTestSupport.week(&e)
        let full = try XCTUnwrap(e.state.productionLine(line))
        XCTAssertEqual(full.workerCount, 4)
        let leaver = e.state.staff(ofBusiness: setup.company).first { $0.int("ln") == line }!.id
        e.update { s, _, _ in s.endContract(ofPerson: leaver) }
        let grain = ProductionTestSupport.stock(e, "grain", in: setup.farm)
        BuildTestSupport.week(&e)
        let after = try XCTUnwrap(e.state.productionLine(line))
        XCTAssertEqual(after.workerCount, 3)
        XCTAssertGreaterThan(after.lastBatches, 0, "still running")
        XCTAssertGreaterThan(ProductionTestSupport.stock(e, "grain", in: setup.farm), grain * 0.9)
        XCTAssertTrue(e.state.reportLines.contains { $0.title.contains("A worker left the farm") })
    }
}
