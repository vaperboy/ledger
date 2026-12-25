import XCTest
import GameCore
@testable import Production

final class ProductionCatalogueTests: XCTestCase {
    let catalogue = try! ProductionCatalogue.bundled()

    func testConstructionMaterialsPresent() {
        for id in ["cement", "steel", "glass", "timber", "bricks", "wiring", "pipes"] {
            XCTAssertEqual(catalogue.good(GoodID(rawValue: id))?.construction, true, id)
        }
        XCTAssertEqual(catalogue.constructionGoods.count, 7)
    }

    func testEveryRecipeReferencesKnownGoods() {
        for recipe in catalogue.recipes {
            for entry in recipe.inputs + recipe.outputs {
                XCTAssertNotNil(catalogue.good(entry.good), "\(recipe.id) \(entry.good.rawValue)")
                XCTAssertGreaterThan(entry.quantity, 0)
            }
            XCTAssertNotNil(catalogue.machineSpec(recipe.machine))
            XCTAssertGreaterThan(recipe.workers, 0)
            XCTAssertGreaterThan(recipe.hoursPerBatch, 0)
        }
    }

    func testEveryGoodIsProducedAndRecipeIDsUnique() {
        for good in catalogue.goods { XCTAssertFalse(catalogue.recipes(producing: good.id).isEmpty, good.id.rawValue) }
        XCTAssertEqual(Set(catalogue.recipes.map(\.id)).count, catalogue.recipes.count)
        XCTAssertEqual(Set(catalogue.goods.map(\.id)).count, catalogue.goods.count)
    }

    func testChainsAreTwoToThreeStepsFromRawGoods() {
        XCTAssertGreaterThanOrEqual(catalogue.chainNames.count, 12)
        for name in catalogue.chainNames {
            let steps = catalogue.chain(name).filter { !$0.isExternal }
            if steps.allSatisfy(\.isExtraction) { continue }
            XCTAssertTrue((2...3).contains(Set(steps.map(\.step)).count), name)
            let rawInputs = steps[0].inputs.allSatisfy { catalogue.good($0.good)?.kind == .raw }
            XCTAssertTrue(steps[0].isExtraction || rawInputs, name)
            for later in steps.dropFirst() {
                let made = Set(steps.filter { $0.step < later.step }.flatMap { $0.outputs.map(\.good) })
                XCTAssertTrue(later.inputs.contains { made.contains($0.good) }, later.id)
            }
        }
    }

    func testEveryMachineKindHasRecipe() {
        for kind in ProductionMachineKind.allCases { XCTAssertFalse(catalogue.recipes(onMachine: kind).isEmpty, "\(kind)") }
    }

    func testEveryRecipeIsProfitableAtBasePrices() {
        for recipe in catalogue.recipes {
            let inputs = recipe.inputs.reduce(0) { $0 + $1.quantity * catalogue.good($1.good)!.basePrice }
            let outputs = recipe.outputs.reduce(0) { $0 + $1.quantity * catalogue.good($1.good)!.basePrice }
            let wages = Double(recipe.workers) * recipe.hoursPerBatch * catalogue.wagePerHour
            let wear = catalogue.machineSpec(recipe.machine)!.wearCostPerBatch
            XCTAssertGreaterThan(outputs, inputs + wages + wear, recipe.id)
        }
    }

    func testSeasonalYieldAveragesOneForFarmGoods() {
        for recipe in catalogue.recipes {
            guard let table = recipe.seasonalYield else { continue }
            XCTAssertEqual(table.count, 4)
            XCTAssertEqual(table.reduce(0, +) / 4, 1, accuracy: 0.001, recipe.id)
        }
        XCTAssertNotNil(catalogue.recipe("extract-grain")?.seasonalYield)
    }

    func testSeasonFromWeek() {
        XCTAssertEqual(ProductionSeason(week: 0), .spring)
        XCTAssertEqual(ProductionSeason(week: 13), .summer)
        XCTAssertEqual(ProductionSeason(week: 30), .autumn)
        XCTAssertEqual(ProductionSeason(week: 51), .winter)
        XCTAssertEqual(ProductionSeason(week: 52), .spring)
    }

    func testPerishableGoodsHaveShelfLife() {
        XCTAssertTrue(catalogue.good(GoodID(rawValue: "milk"))!.isPerishable)
        XCTAssertFalse(catalogue.good(GoodID(rawValue: "steel"))!.isPerishable)
    }
}
