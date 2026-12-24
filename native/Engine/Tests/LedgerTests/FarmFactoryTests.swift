import XCTest
import GameCore
import Countries
import Finance
import Production
import Property
@testable import Businesses
@testable import SaveSystem
@testable import Simulation

final class FarmFactoryTests: XCTestCase {
    func company(_ trade: String, weeks: Int = 0) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 11)
        let id = ScenarioTests.start(&e, trade)
        for _ in 0..<(weeks * 7) { _ = e.nextDay() }
        return (e, id)
    }

    func testANewFarmOpensWithAWorkingLineAndAutoSell() throws {
        let (e, id) = try company("farm", weeks: 6)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.status, .open)
        let lines = FarmFactory.lines(e.state, companyID: id)
        XCTAssertEqual(lines.map(\.recipeID), ["extract-grain"])
        XCTAssertGreaterThan(lines[0].lastBatches, 0)
        XCTAssertTrue(GoodsMarket.autoSellGoods(e.state).contains(GoodID(rawValue: "grain")))
        XCTAssertGreaterThan(co.lastWeek.revenue, 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAFarmWithoutALineEarnsNothing() throws {
        var (e, id) = try company("farm", weeks: 2)
        e.update { s, _, _ in s.productionLines = [] }
        for _ in 0..<(4 * 7) { _ = e.nextDay() }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.lastWeek.revenue, 0)
        XCTAssertEqual(co.lastWeek.units, 0)
    }

    func testAnOldFarmIsConvertedWithMachinesAtNoValue() throws {
        var (e, id) = try company("farm", weeks: 2)
        e.update { s, _, _ in
            for line in s.productionLines { for m in s.machineRecords(inLine: line.id) { try? s.holdings.remove(m.ref) } }
            s.productionLines = []
        }
        let cash = e.state.cash
        let worth = e.netWorth.total
        e.update { s, _, _ in FarmFactory.convert(&s) }
        let lines = FarmFactory.lines(e.state, companyID: id)
        XCTAssertEqual(lines.count, 1)
        XCTAssertGreaterThan(e.state.machineCount(inLine: lines[0].id), 0)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(e.netWorth.total, worth, accuracy: 1)
        e.update { s, _, _ in FarmFactory.convert(&s) }
        XCTAssertEqual(FarmFactory.lines(e.state, companyID: id).count, 1)
    }

    func testTheSaveStepGivesAnOldFarmItsLineAndKeepsTheMoney() throws {
        var (e, id) = try company("farm", weeks: 2)
        e.update { s, _, _ in
            for line in s.productionLines { for m in s.machineRecords(inLine: line.id) { try? s.holdings.remove(m.ref) } }
            s.productionLines = []
        }
        let raw = try XCTUnwrap(JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(e.state)).object)
        let after = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(JSONValue.object(FarmLineMigration.apply(raw))))
        XCTAssertEqual(FarmFactory.lines(after, companyID: id).count, 1)
        XCTAssertEqual(after.cash, e.state.cash)
        XCTAssertEqual(Ledger.gaps(after).count, Ledger.gaps(e.state).count)
    }

    func testAFarmStillBeingSetUpBuysItsLineFromTheChecklist() throws {
        var e = try ScenarioTests.engine("UK", seed: 11)
        var id = 0
        e.update { s, data, ctx in
            guard case .success(let i) = CompanySetup.create(&s, tradeID: "farm", cityID: s.player.cityID, data: data, context: ctx) else { return }
            id = i
            Payments.injectCash(&s, companyID: id, amount: 20_000_000)
        }
        XCTAssertNotNil(e.openingChecklist(companyID: id).first { $0.id == "line" && !$0.isDone })
        XCTAssertNotNil(e.setUpProductionLines(companyID: id).failure)
        e.update { s, data, _ in
            let bd = data.catalog["farm"]!
            let listings = CompanySetup.listings(for: s.company(id)!, bd, World(state: s, data: data))
            _ = CompanySetup.setPremises(&s, companyID: id, listing: listings[0], data: data)
        }
        let cash = e.state.cash
        let worth = e.netWorth.total
        XCTAssertNil(e.setUpProductionLines(companyID: id).failure)
        XCTAssertLessThan(e.state.cash, cash)
        XCTAssertEqual(e.netWorth.total, worth, accuracy: 1)
        XCTAssertNotNil(e.openingChecklist(companyID: id).first { $0.id == "line" && $0.isDone })
    }

    func testEveryFarmAndFactoryChoiceHasARecipe() throws {
        let catalogue = try XCTUnwrap(GoodsUse.catalogue)
        let e = try ScenarioTests.engine("UK", seed: 11)
        for (trade, knob) in [("farm", "mix"), ("factory", "line")] {
            let bd = try XCTUnwrap(e.data.catalog[trade])
            let options = try XCTUnwrap(bd.knobs.first { $0.id == knob }?.options)
            let recipes = trade == "farm" ? FarmFactory.farmRecipes.map { [$0] } : FarmFactory.factoryRecipes
            XCTAssertEqual(options.count, recipes.count, trade)
            for id in recipes.flatMap({ $0 }) { XCTAssertNotNil(catalogue.recipe(id), id) }
        }
    }
}
