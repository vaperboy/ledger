import XCTest
import GameCore
import Finance
import Businesses
import Property
import Production
@testable import Simulation

final class BuildTwoYearTests: XCTestCase {
    private let glass = GoodID(rawValue: "glass")
    private let bread = GoodID(rawValue: "bread")
    private let sand = GoodID(rawValue: "sand")
    private let limestone = GoodID(rawValue: "limestone")

    private func refillWorkers(_ e: inout GameEngine, company: Int) throws {
        let catalogue = BuildTestSupport.rules(e).production
        for line in e.state.productionLines {
            let needed = catalogue.recipe(line.recipeID)?.workers ?? 0
            let have = e.state.workers(inLine: line.id, business: company, wagePerHourBasis: catalogue.workerHoursPerWeek).count
            guard have < needed else { continue }
            for id in ProductionTestSupport.hireWorkers(&e, company: company, count: needed - have) { try e.assignProductionWorker(line: line.id, personID: id).get() }
        }
    }

    func testTwoYearsOfAHouseBuiltByYourselfAFactoryBuiltByAProjectManagerAndABreadChainWithTheMoneyAddingUp() throws {
        var e = try BuildTestSupport.engine(seed: 5)
        let company = ScenarioTests.start(&e, "cafe")
        let city = BuildTestSupport.cityID(e)
        let tuning = BuildTestSupport.rules(e).property

        let housePlot = try e.buyPlot(cityID: city, district: "Riverside", intendedKind: .house).get()
        let housePlan = ConstructionPlanner.plan(kind: .house, scope: .newBuilding(floors: 1), luxury: 1, country: e.state.homeCountryCode, tuning: tuning)
        BuildTestSupport.stockYard(&e, materials: housePlan.materials)
        let builders = BuildTestSupport.hireBuilders(&e, count: housePlan.crewNeeded)
        let houseProject = try e.startBuild(plot: housePlot, kind: .house, floors: 1, mode: .selfManaged).get()
        try e.assignBuildCrew(projectID: houseProject, personIDs: builders).get()

        let farmProject = try e.startBuild(plot: try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .farm).get(), kind: .farm, floors: 1, mode: .projectManager).get()
        let factoryProject = try e.startBuild(plot: try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .factory).get(), kind: .factory, floors: 1, mode: .projectManager).get()
        XCTAssertNotNil(e.state.buildProject(farmProject))
        XCTAssertNotNil(e.state.buildProject(factoryProject))

        var houseHandled = false, farmHandled = false, factoryHandled = false
        var breadSold = 0.0, glassSold = 0.0, rentSeen = 0.0
        var maxStock = 0.0

        for _ in 0..<104 {
            ScenarioTests.play(&e, days: 7)
            let built = e.state.buildingsOwned()
            if !houseHandled, let house = built.first(where: { $0.kind == .house }) {
                houseHandled = true
                XCTAssertTrue(e.state.builderCrew().count == builders.count)
                for id in builders { e.dismissBuilder(personID: id) }
                try e.setInsured(building: house.assetRef, insured: true).get()
                try e.setTownRent(building: house.assetRef).get()
            }
            if !farmHandled, let farm = built.first(where: { $0.kind == .farm }) {
                farmHandled = true
                try e.assignBusiness(building: farm.assetRef, businessID: company).get()
                for recipe in BuildTestSupport.rules(e).production.chain("bread") {
                    _ = try ProductionTestSupport.runLine(&e, recipe: recipe.id, in: farm.assetRef, machine: recipe.machine, workers: recipe.workers, company: company)
                }
            }
            if !factoryHandled, let factory = built.first(where: { $0.kind == .factory }) {
                factoryHandled = true
                try e.assignBusiness(building: factory.assetRef, businessID: company).get()
                _ = try ProductionTestSupport.runLine(&e, recipe: "smelt-glass", in: factory.assetRef, machine: .furnace, workers: 3, company: company)
            }
            try refillWorkers(&e, company: company)
            for building in built {
                if building.kind == .farm, e.state.stock(of: bread, in: building.assetRef) > 0 {
                    breadSold += try e.sellLeftoversToTown(building: building.assetRef, good: bread).get()
                }
                if building.kind == .factory {
                    if e.state.productionLines.contains(where: { $0.building == building.assetRef.id }) {
                        _ = e.buyStockFromTown(good: sand, quantity: 240, building: building.assetRef)
                        _ = e.buyStockFromTown(good: limestone, quantity: 24, building: building.assetRef)
                    }
                    if e.state.stock(of: glass, in: building.assetRef) > 0 {
                        glassSold += try e.sellLeftoversToTown(building: building.assetRef, good: glass).get()
                    }
                }
                if case .rentedToTown(let tenancy) = building.use { rentSeen = max(rentSeen, tenancy.occupancy) }
            }
            maxStock = max(maxStock, e.state.stockValue())
            XCTAssertGreaterThanOrEqual(e.state.cash, 0)
        }

        let kinds = Set(e.state.buildingsOwned().map(\.kind))
        XCTAssertEqual(kinds, [.house, .farm, .factory])
        XCTAssertTrue(e.state.buildProjects.isEmpty)
        XCTAssertTrue(e.state.plotsOwned().isEmpty, "every plot became a building")
        XCTAssertTrue(houseHandled && farmHandled && factoryHandled)
        XCTAssertGreaterThan(breadSold, 0, "the bread chain made bread the town bought")
        XCTAssertGreaterThan(glassSold, 0, "the factory line made glass the town bought")
        XCTAssertGreaterThan(rentSeen, 0.5, "the town moved into the house")
        XCTAssertTrue(e.state.productionLines.allSatisfy { $0.lastBatches >= 0 })
        XCTAssertTrue(e.state.productionLines.contains { $0.lastBatches > 0 })
        for building in e.state.buildingsOwned() {
            XCTAssertGreaterThan(e.state.buildingValue(building.assetRef), 0)
            XCTAssertGreaterThan(building.condition, 50)
        }
        let house = try XCTUnwrap(e.state.buildingsOwned().first { $0.kind == .house })
        XCTAssertEqual(house.buildCost, housePlan.buildCost, accuracy: 1)
        let factory = try XCTUnwrap(e.state.buildingsOwned().first { $0.kind == .factory })
        XCTAssertEqual(factory.buildCost, ConstructionPlanner.plan(kind: .factory, scope: .newBuilding(floors: 1), luxury: 1, country: e.state.homeCountryCode, tuning: tuning).buildCost * 1.18, accuracy: 1)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "cash equals the opening cash plus every movement: \(Ledger.gaps(e.state))")
        XCTAssertGreaterThan(e.netWorth.total, 0)
    }
}
