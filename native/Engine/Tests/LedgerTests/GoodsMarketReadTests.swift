import XCTest
import GameCore
import Finance
import Property
import Production
@testable import Businesses
@testable import Simulation

final class GoodsMarketReadTests: XCTestCase {
    private let grain = GoodID(rawValue: "grain")
    private let timber = GoodID(rawValue: "timber")

    func testAMaterialShowsItsPriceSellersAndOnlyTheHistoryThatExists() throws {
        var e = try BuildTestSupport.engine()
        let row = try XCTUnwrap(e.goodsRow(timber))
        XCTAssertEqual(row.price, try XCTUnwrap(e.goodsMarketQuote(timber, countryCode: "UK")).price, accuracy: 0.01)
        XCTAssertNil(row.monthChange, "no month has been played")
        XCTAssertTrue(e.goodsRows().contains { $0.good == timber })
        let page = try XCTUnwrap(e.goodsPage(timber))
        XCTAssertEqual(page.history, [row.price])
        let imports = try XCTUnwrap(page.sellers.first { $0.isImport })
        XCTAssertEqual(imports.unitPrice, try XCTUnwrap(e.importQuote(timber, quantity: 1)).unitPrice, accuracy: 0.01)
        XCTAssertNil(imports.available)

        e.update { s, data, _ in
            for day in 1...42 {
                s.day = day
                GoodsMarket.wanted(&s, self.timber, "UK", units: 5_000)
                GoodsMarket.step(&s, countries: data.countries)
            }
        }
        let later = try XCTUnwrap(e.goodsRow(timber))
        XCTAssertEqual(later.level, .scarce)
        XCTAssertGreaterThan(try XCTUnwrap(later.monthChange), 0.02)
        XCTAssertEqual(try XCTUnwrap(e.goodsPage(timber)).history.count, 7)
    }

    func testGoodsOfOtherPlayersAreTheSellers() throws {
        var e = try BuildTestSupport.engine()
        e.mirrorServerGoods([ServerGoodsListing(serverID: "a", sellerName: "Sam", mine: false, countryCode: "UK", good: "timber", quantity: 40, unitPrice: 12, daysLeft: 5)])
        let page = try XCTUnwrap(e.goodsPage(timber))
        XCTAssertEqual(page.row.forSale, 40)
        let player = try XCTUnwrap(page.sellers.first { !$0.isImport })
        XCTAssertEqual(player.name, "Sam")
        XCTAssertEqual(player.available, 40)
        XCTAssertEqual(e.marketBuyRoute(listingID: try XCTUnwrap(player.listingID)), .server("a"))
    }

    func testTheMissingMaterialsOfAnOwnBuildAreImportedInOneStep() throws {
        var e = try BuildTestSupport.engine()
        XCTAssertTrue(e.buildNeeds().isEmpty)
        let plot = try e.buyPlot(cityID: BuildTestSupport.cityID(e), district: "Outskirts", intendedKind: .house).get()
        _ = try e.startBuild(plot: plot, kind: .house, floors: 1, luxury: 1, mode: .selfManaged).get()
        let needs = e.buildNeeds()
        XCTAssertFalse(needs.isEmpty)
        let cash = e.state.cash
        let total = try e.importBuildNeeds().get()
        XCTAssertEqual(total, needs.reduce(0) { $0 + Double($1.quantity) * $1.unitPrice }, accuracy: total * 0.02)
        XCTAssertEqual(cash - e.state.cash, total, accuracy: 1)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testMaterialsOnTheWayAreNotOrderedTwice() throws {
        var e = try BuildTestSupport.engine()
        let plot = try e.buyPlot(cityID: BuildTestSupport.cityID(e), district: "Outskirts", intendedKind: .house).get()
        _ = try e.startBuild(plot: plot, kind: .house, floors: 1, luxury: 1, mode: .selfManaged).get()
        _ = try e.importBuildNeeds().get()
        let cash = e.state.cash
        XCTAssertTrue(e.buildNeeds().isEmpty)
        XCTAssertThrowsError(try e.importBuildNeeds().get())
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.001)
        let project = try XCTUnwrap(e.buildOverview().projects.first)
        XCTAssertEqual(project.missingMaterialsCost, 0, accuracy: 0.001)
    }

    func testThePlanWalksFromLandToAWorkingLine() throws {
        var e = try BuildTestSupport.engine()
        let recipe = try XCTUnwrap(BuildTestSupport.rules(e).production.recipes.first { !$0.isExtraction && $0.outputs.first?.good == timber })
        let own = try XCTUnwrap(e.productionPlan(recipeID: recipe.id, makingInputs: true))
        let bought = try XCTUnwrap(e.productionPlan(recipeID: recipe.id, makingInputs: false))
        XCTAssertTrue(own.canMakeInputs)
        XCTAssertEqual(own.stages.map(\.building), [.farm, .factory])
        XCTAssertEqual(bought.stages.map(\.building), [.factory])
        XCTAssertFalse(bought.bought.isEmpty)
        XCTAssertTrue(own.bought.isEmpty)
        XCTAssertGreaterThan(own.setupCost, bought.setupCost)
        XCTAssertGreaterThan(own.weeklyProfit, bought.weeklyProfit)
        XCTAssertNotNil(own.paybackWeeks)
        XCTAssertEqual(own.next, .buyPlot(.farm))

        let company = ScenarioTests.start(&e, "cafe")
        let factory = BuildTestSupport.addBuilding(&e, kind: .factory)
        XCTAssertEqual(try XCTUnwrap(e.productionPlan(recipeID: recipe.id, makingInputs: false)).next, .openBuilding(factory.id))
        try e.assignBusiness(building: factory, businessID: company).get()
        XCTAssertEqual(try XCTUnwrap(e.productionPlan(recipeID: recipe.id, makingInputs: false)).next, .startLine(buildingID: factory.id, recipeID: recipe.id))
        let line = try e.startProductionLine(building: factory, recipeID: recipe.id).get()
        XCTAssertEqual(try XCTUnwrap(e.productionPlan(recipeID: recipe.id, makingInputs: false)).next, .workLine(buildingID: factory.id, lineID: line))
    }

    func testAFactoryLineShowsWhatItSoldThisWeek() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let line = try e.startProductionLine(building: setup.farm, recipeID: "extract-grain").get()
        _ = try e.placeStock(good: grain, quantity: 900, building: setup.farm).get()
        let before = try XCTUnwrap(e.factoryLine(line))
        XCTAssertEqual(before.stock, 900, accuracy: 0.001)
        XCTAssertNil(before.machineCondition)
        XCTAssertEqual(before.soldByHand.units, 0)
        let byHand = try e.sellAtMarket(good: grain, quantity: 100, building: setup.farm).get()
        e.setAutoSell(grain, on: true)
        e.update { s, data, _ in s.runAutoSell(data: data) }
        let after = try XCTUnwrap(e.factoryLine(line))
        XCTAssertTrue(after.autoSells)
        XCTAssertEqual(after.soldByHand.units, 0, "a new sales week starts with the automatic run")
        XCTAssertGreaterThan(after.soldAutomatically.units, 0)
        XCTAssertEqual(after.stock, before.stock - 100 - after.soldAutomatically.units, accuracy: 0.01)
        XCTAssertGreaterThan(byHand, 0)
    }
}
