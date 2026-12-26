import XCTest
import GameCore
import Businesses
import Finance
import Property
import Production
@testable import Simulation

final class BuildReadModelTests: XCTestCase {
    func testANewPlayerHasAnEmptyOverview() throws {
        let e = try BuildTestSupport.engine()
        XCTAssertTrue(e.buildOverview().isEmpty)
    }

    func testPlotProjectAndBuildingShowTheirStagesAndFees() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let offer = try XCTUnwrap(e.plotOffers(cityID: city, kind: .house).first { $0.district == "Outskirts" })
        let cash = e.state.cash
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .house).get()
        XCTAssertEqual(cash - e.state.cash, offer.price, accuracy: 1)
        let plotRead = try XCTUnwrap(e.buildOverview().plots.first)
        XCTAssertEqual(plotRead.district, "Outskirts")
        XCTAssertEqual(plotRead.intendedKind, .house)
        XCTAssertNil(plotRead.projectID)
        let quote = try XCTUnwrap(e.buildQuote(plot: plot, kind: .house, floors: 1, luxury: 1, mode: .projectManager))
        XCTAssertEqual(quote.managerFee, quote.buildCost * 0.18, accuracy: 1)
        let beforeStart = e.state.cash
        let projectID = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager).get()
        XCTAssertEqual(beforeStart - e.state.cash, quote.upfront, accuracy: 2)
        var project = try XCTUnwrap(e.buildProject(projectID))
        XCTAssertEqual(project.wait, .permit)
        XCTAssertEqual(project.weeksLeft, quote.permitWeeks + quote.weeks)
        XCTAssertEqual(e.buildOverview().plots.first?.projectID, projectID)
        BuildTestSupport.week(&e, count: quote.permitWeeks + 1)
        project = try XCTUnwrap(e.buildProject(projectID))
        XCTAssertNotEqual(project.wait, .permit)
        XCTAssertGreaterThan(project.progress, 0)
        BuildTestSupport.week(&e, count: quote.weeks + 2)
        let overview = e.buildOverview()
        XCTAssertTrue(overview.projects.isEmpty)
        XCTAssertTrue(overview.plots.isEmpty)
        let building = try XCTUnwrap(overview.buildings.first)
        XCTAssertEqual(building.kind, .house)
        XCTAssertEqual(building.usage, .empty)
        XCTAssertEqual(building.cityName, plotRead.cityName)
    }

    func testSelfManagedProjectShowsMissingMaterialsAndCrew() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .house).get()
        let projectID = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .selfManaged).get()
        BuildTestSupport.week(&e, count: 20)
        let project = try XCTUnwrap(e.buildProject(projectID))
        XCTAssertTrue(project.materials.contains { $0.missing > 0 })
        XCTAssertGreaterThan(project.missingMaterialsCost, 0)
        XCTAssertEqual(project.crewAssigned, 0)
        XCTAssertNotEqual(project.wait, .permit)
    }

    func testRefusalDryRunsSayWhyAndChangeNothing() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .house).get()
        XCTAssertNil(e.startBuildRefusal(plot: plot, kind: .house, floors: 1, luxury: 1, mode: .selfManaged))
        XCTAssertEqual(e.startBuildRefusal(plot: plot, kind: .house, floors: 99, luxury: 1, mode: .selfManaged), .wrongFloors)
        let why = try XCTUnwrap(e.buildKinds(forPlot: plot).first { $0.kind == .casino }?.zoneRefusal)
        XCTAssertEqual(e.startBuildRefusal(plot: plot, kind: .casino, floors: 1, luxury: 1, mode: .selfManaged), .zone(why))
        let before = e.state.cash
        let plots = e.buildOverview().plots.count
        XCTAssertNil(e.buyPlotRefusal(cityID: city, district: "Centre", kind: .shop))
        XCTAssertEqual(e.state.cash, before)
        XCTAssertEqual(e.buildOverview().plots.count, plots)
        e.update { s, _, _ in Ledger.set(&s, to: 5) }
        XCTAssertEqual(e.buyPlotRefusal(cityID: city, district: "Centre", kind: .shop), .notEnoughCash)
        XCTAssertEqual(e.startBuildRefusal(plot: plot, kind: .house, floors: 1, luxury: 1, mode: .projectManager), .notEnoughCash)
    }

    func testKindsMarkWhatFitsThePlot() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .house).get()
        let kinds = e.buildKinds(forPlot: plot)
        XCTAssertEqual(kinds.count, BuildingKind.allCases.count)
        XCTAssertNil(try XCTUnwrap(kinds.first { $0.kind == .house }).zoneRefusal)
        XCTAssertNotNil(try XCTUnwrap(kinds.first { $0.kind == .casino }).zoneRefusal)
    }

    func testTownRentInsuranceAndBusinessUseShowInTheBuildingRead() throws {
        var e = try BuildTestSupport.engine()
        let house = BuildTestSupport.addBuilding(&e, kind: .house)
        var read = try XCTUnwrap(e.buildBuilding(house.id))
        XCTAssertTrue(read.rentable)
        XCTAssertFalse(read.insured)
        try e.setInsured(building: house, insured: true).get()
        let rent = try e.setTownRent(building: house).get()
        read = try XCTUnwrap(e.buildBuilding(house.id))
        XCTAssertEqual(read.usage, .townTenants)
        XCTAssertEqual(read.rentPerUnit, rent, accuracy: 0.01)
        XCTAssertEqual(read.rentPerUnit, read.fairRentPerUnit, accuracy: 0.01)
        XCTAssertTrue(read.insured)
        XCTAssertGreaterThan(read.monthlyPremium, 0)
        let fair = read.fairRentPerUnit
        let cheap = try XCTUnwrap(e.rentForecast(building: house, rentPerUnit: fair * 0.6))
        let dear = try XCTUnwrap(e.rentForecast(building: house, rentPerUnit: fair * 1.6))
        XCTAssertGreaterThan(cheap.occupancy, dear.occupancy)
        XCTAssertGreaterThan(read.floorsMax, 0)
        XCTAssertFalse(read.canAddRooms)
        try e.stopTownRent(building: house).get()
        let company = ScenarioTests.start(&e, "cafe")
        try e.assignBusiness(building: house, businessID: company).get()
        read = try XCTUnwrap(e.buildBuilding(house.id))
        guard case .business(let id, let name) = read.usage else { return XCTFail("not used by a business") }
        XCTAssertEqual(id, company)
        XCTAssertFalse(name.isEmpty)
        XCTAssertEqual(e.buildBusinessChoices().map(\.id), e.state.liveCompanies.map(\.id))
    }

    func testFarmShowsLinesStockAndWorkers() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let recipes = e.productionRecipes(building: setup.farm)
        XCTAssertTrue(recipes.contains { $0.id == "extract-grain" })
        let line = try ProductionTestSupport.runLine(&e, recipe: "extract-grain", in: setup.farm, machine: .harvester, workers: 2, company: setup.company)
        XCTAssertEqual(e.productionWorkers(line: line).filter { $0.lineID == line }.count, 2)
        BuildTestSupport.week(&e, count: 2)
        let farm = try XCTUnwrap(e.buildBuilding(setup.farm.id))
        XCTAssertTrue(farm.isProduction)
        let read = try XCTUnwrap(farm.lines.first)
        XCTAssertEqual(read.machinesWorking, 1)
        XCTAssertEqual(read.workersAssigned, 2)
        XCTAssertFalse(farm.stock.isEmpty)
        let good = try XCTUnwrap(farm.stock.first)
        XCTAssertGreaterThan(good.marketPrice, 0)
        let before = e.state.cash
        let sold = try e.sellAtMarket(good: good.good, building: setup.farm).get()
        XCTAssertEqual(e.state.cash - before, sold, accuracy: 1)
        XCTAssertTrue(try XCTUnwrap(e.buildBuilding(setup.farm.id)).stock.filter { $0.good == good.good }.isEmpty)
    }

    func testTheRecipeQuoteShowsALossAndAnOutputTheCountryCannotBuyBeforeTheLineStarts() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        func steel() throws -> ProductionQuoteRead { try XCTUnwrap(e.productionRecipes(building: setup.farm).first { $0.id == "smelt-steel" }).quote }
        let fair = try steel()
        XCTAssertFalse(fair.losesMoney)
        XCTAssertFalse(fair.losesMoneyOnImports)
        XCTAssertGreaterThan(fair.weeklyImportedInputs, fair.weeklyInputs)
        XCTAssertEqual(fair.weeklyOutput, 8)
        XCTAssertFalse(fair.makesMoreThanTheCountryBuys)
        let country = try XCTUnwrap(e.state.building(setup.farm)).plot.country
        let dearOre = try XCTUnwrap(e.goodsMarketQuote(GoodID(rawValue: "ironOre"), countryCode: country)).price * 3
        e.applyGoodsMarketQuotes([GoodsMarketQuote(good: GoodID(rawValue: "ironOre"), countryCode: country, price: dearOre, demand: 1, supply: 1)])
        XCTAssertTrue(try steel().losesMoney)
        e.applyGoodsMarketQuotes([GoodsMarketQuote(good: GoodID(rawValue: "steel"), countryCode: country, price: 1, demand: 7, supply: 1)])
        XCTAssertTrue(try steel().makesMoreThanTheCountryBuys)
    }

    func testBuildersShowTheirProject() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .house).get()
        let project = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .selfManaged).get()
        let ids = BuildTestSupport.hireBuilders(&e, count: 2)
        XCTAssertEqual(e.buildOverview().builders.map(\.id), ids.sorted())
        XCTAssertTrue(e.buildOverview().builders.allSatisfy { $0.projectID == nil })
        try e.assignBuildCrew(projectID: project, personIDs: [ids[0]]).get()
        let overview = e.buildOverview()
        XCTAssertEqual(overview.builders.first { $0.id == ids[0] }?.projectID, project)
        XCTAssertNil(overview.builders.first { $0.id == ids[1] }?.projectID)
        XCTAssertEqual(e.buildProject(project)?.crewAssigned, 1)
        XCTAssertGreaterThan(overview.crewWeeklyPay, 0)
        XCTAssertEqual(overview.crewWeeklyPay, overview.newBuilderMonthlyWage * 12 / 52 * 2, accuracy: 0.01)
    }

    func testRunBuildWeeksFinishesABuildWithoutMovingTheCalendar() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .house).get()
        let project = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager).get()
        let weeks = try XCTUnwrap(e.buildProject(project)).weeksLeft
        let week = e.state.week
        e.runBuildWeeks(weeks + 2)
        XCTAssertEqual(e.state.week, week)
        XCTAssertEqual(e.buildOverview().buildings.count, 1)
        XCTAssertTrue(e.buildOverview().projects.isEmpty)
    }
}
