import XCTest
import GameCore
import Finance
import Businesses
import Property
import Production
@testable import Simulation

final class BuildBooksAndSaleTests: XCTestCase {
    private let bread = GoodID(rawValue: "bread")

    func testTownRentIsBookedAsRevenueInThePlayersBooks() throws {
        var e = try BuildTestSupport.engine()
        let apartments = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 2)
        try e.setTownRent(building: apartments).get()
        BuildTestSupport.week(&e, count: 12)
        let revenue = e.state.books.year["rev", default: 0]
        let cash = e.state.cash
        BuildTestSupport.month(&e)
        let rent = e.state.cash - cash
        XCTAssertGreaterThan(rent, 0)
        XCTAssertEqual(e.state.books.year["rev", default: 0] - revenue, rent, accuracy: 1)
    }

    func testPremiumUpkeepAndRepairsAreBookedAsCostsAndSalesToTheTownAsRevenueWithCostOfGoods() throws {
        var e = try BuildTestSupport.engine()
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm, insured: true)
        let upkeep0 = e.state.books.year["oth", default: 0]
        BuildTestSupport.week(&e)
        XCTAssertGreaterThan(e.state.books.year["oth", default: 0], upkeep0)
        BuildTestSupport.month(&e)
        XCTAssertGreaterThan(e.state.books.year["ins", default: 0], 0)
        _ = try e.buyStockFromTown(good: bread, quantity: 1000, building: farm).get()
        let revenue = try e.sellLeftoversToTown(building: farm, good: bread).get()
        XCTAssertEqual(e.state.books.year["rev", default: 0], revenue, accuracy: 1)
        XCTAssertEqual(e.state.books.year["cogs", default: 0], 1000 * BuildTestSupport.rules(e).production.good(bread)!.basePrice, accuracy: 1)
    }

    func testRentFlowsIntoTheOneIncomeTax() throws {
        var e = try BuildTestSupport.engine()
        let apartments = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 3)
        try e.setTownRent(building: apartments).get()
        BuildTestSupport.week(&e, count: 20)
        var before = 0.0
        e.update { s, _, ctx in before = ProfitTax.assess(s, context: ctx).tax }
        for _ in 0..<6 { BuildTestSupport.month(&e) }
        e.update { s, _, ctx in XCTAssertGreaterThan(ProfitTax.assess(s, context: ctx).tax, before) }
    }

    func testAForcedSaleOfABuildingLeavesNoStockInIt() throws {
        var e = try BuildTestSupport.engine()
        let warehouse = BuildTestSupport.addBuilding(&e, kind: .warehouse)
        _ = try e.buyStockFromTown(good: .bricks, quantity: 500, building: warehouse).get()
        let lots = e.state.stockValue()
        XCTAssertGreaterThan(lots, 0)
        e.update { s, _, _ in Ledger.set(&s, to: -(lots * 0.75 + 1)) }
        let outcome = e.update2 { ForcedSale.run(&$0) }
        XCTAssertNil(e.state.building(warehouse), "the building was sold")
        XCTAssertTrue(outcome.soldNames.contains("an empty building"))
        XCTAssertTrue(e.state.stockLots(in: warehouse).isEmpty)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testStockInABuildingMovesToTheYardWhenTheBuildingGoes() throws {
        var e = try BuildTestSupport.engine()
        let warehouse = BuildTestSupport.addBuilding(&e, kind: .warehouse)
        _ = try e.buyStockFromTown(good: .bricks, quantity: 500, building: warehouse).get()
        let value = e.state.stockValue()
        e.update { s, _, _ in
            s.moveLotsToYard(from: warehouse)
            _ = try? s.holdings.remove(warehouse)
        }
        XCTAssertTrue(e.state.stockLots(in: warehouse).isEmpty)
        XCTAssertEqual(e.state.stockLots(in: e.state.yardWarehouse().building).map(\.quantity), [500])
        XCTAssertEqual(e.state.stockValue(), value, accuracy: 0.001)
    }
}
