import XCTest
import GameCore
import Finance
import Property
import Production
import Businesses
@testable import SaveSystem
@testable import Simulation

final class OneStockFormatTests: XCTestCase {
    func testMarketBoughtMaterialsAreUsedByASelfManagedBuild() throws {
        var e = try BuildTestSupport.engine()
        let plot = try e.buyPlot(cityID: BuildTestSupport.cityID(e), district: "Riverside", intendedKind: .house).get()
        let builders = BuildTestSupport.hireBuilders(&e, count: 4)
        let project = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .selfManaged).get()
        try e.assignBuildCrew(projectID: project, personIDs: builders).get()
        let plan = try XCTUnwrap(e.state.buildProject(project)).project.plan
        e.update { s, _, _ in
            for (good, quantity) in plan.materials.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                s.addMarketStock(owner: s.playerOwner, good: good, quantity: quantity, unitCost: 10, countryCode: s.homeCountryCode)
            }
        }
        BuildTestSupport.week(&e, count: plan.permitWeeks + plan.weeks)
        XCTAssertNil(e.state.buildProject(project))
        XCTAssertEqual(e.state.stockHeld(of: .timber), 0)
    }

    func testMarketBoughtFlourIsUsedByABakeryLine() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let flour = GoodID(rawValue: "flour")
        e.update { s, _, _ in s.addMarketStock(owner: s.playerOwner, good: flour, quantity: 5000, unitCost: 5, countryCode: s.homeCountryCode) }
        _ = try ProductionTestSupport.runLine(&e, recipe: "bake-bread", in: setup.farm, machine: .oven, workers: 3, company: setup.company)
        BuildTestSupport.week(&e)
        XCTAssertGreaterThan(ProductionTestSupport.stock(e, "bread", in: setup.farm), 0)
        XCTAssertLessThan(e.state.stockHeld(of: flour), 5000)
    }

    func testProducedGoodsAreStockForBusinesses() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        _ = try ProductionTestSupport.runLine(&e, recipe: "extract-grain", in: setup.farm, machine: .harvester, workers: 2, company: setup.company)
        BuildTestSupport.week(&e)
        let grain = GoodID(rawValue: "grain")
        XCTAssertGreaterThan(e.state.marketStockQuantity(of: e.state.playerOwner, good: grain, countryCode: e.state.homeCountryCode, forBusiness: setup.company), 0)
    }

    func testOldStockLotsMigrateExactly() throws {
        let raw: [String: JSONValue] = [
            "country": .string("UK"),
            "hold": .array([
                .object(["k": .string("building"), "id": 4, "o": .string("p:me"), "d": .object(["bp": .object(["country": .string("SE")])])]),
                .object(["k": .string("stockLot"), "id": 7, "o": .string("p:me"), "d": .object(["sg": .string("timber"), "quantity": 12.5, "unitCost": 3, "sw": 9, "sh": 4, "value": 37.5])]),
                .object(["k": .string("stockLot"), "id": 8, "o": .string("p:me"), "d": .object(["sg": .string("bricks"), "quantity": 100, "unitCost": 2, "sw": 3, "sh": 0, "value": 200])]),
                .object(["k": .string("stockLot"), "id": 10, "o": .string("p:me"), "d": .object(["sg": .string("bread"), "quantity": 200, "unitCost": 0.5, "sw": 1, "sh": 4, "value": 100])]),
                .object(["k": .string("stockLot"), "id": 9, "o": .string("p:me"), "d": .object(["sg": .string("flour"), "sq": 40, "su": 1.5, "sw": 2, "sh": 0, "value": 60, "cc": .string("NO"), "bid": 3])]),
            ])
        ]
        let lots = try XCTUnwrap(StockLotMigration.apply(raw)["hold"]?.array)
        XCTAssertEqual(lots[1]["d"], .object(["sg": .string("timber"), "sq": 12.5, "su": 3, "sw": 9, "sh": 4, "value": 37.5, "cc": .string("SE")]))
        XCTAssertEqual(lots[2]["d"], .object(["sg": .string("bricks"), "sq": 100, "su": 2, "sw": 3, "sh": 0, "value": 200, "cc": .string("UK")]))
        XCTAssertEqual(lots[3]["d"], .object(["sg": .string("bread"), "sq": 10, "su": 10, "sw": 1, "sh": 4, "value": 100, "cc": .string("SE")]))
        XCTAssertEqual(lots[4]["d"], .object(["sg": .string("flour"), "sq": 2, "su": 30, "sw": 2, "sh": 0, "value": 60, "cc": .string("NO"), "bid": 3]))
    }

    func testConstructionUsesTheMarketPriceList() throws {
        let e = try BuildTestSupport.engine()
        let catalog = MarketCatalog(state: e.state, data: e.data)
        let tuning = BuildTestSupport.rules(e).property
        for good in GoodID.buildingMaterials {
            XCTAssertEqual(tuning.materialPrice(good), try XCTUnwrap(catalog.goodBase(good, countryCode: "UK")), accuracy: 0.001, good.rawValue)
        }
    }
}
