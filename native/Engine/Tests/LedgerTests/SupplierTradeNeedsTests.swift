import XCTest
import GameCore
import Production
import Businesses
@testable import Simulation

final class SupplierTradeNeedsTests: XCTestCase {
    private func needs(_ trade: String) throws -> Set<String> {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5)
        let id = ScenarioTests.start(&e, trade)
        return Set(e.state.supplierNeeds(of: try XCTUnwrap(e.state.company(id)), data: e.data).map { $0.good.rawValue })
    }

    func testDealersBuyOnlyOverheadServicesNotVehiclesOrConsumables() throws {
        let services: Set<String> = ["legal", "accounting", "marketing", "guards", "tempstaff", "power"]
        for trade in ["cardealer", "usedcar"] {
            let bought = try needs(trade)
            XCTAssertTrue(bought.isSubset(of: services), "\(trade) buys \(bought.subtracting(services))")
        }
    }

    func testNoTradeBuysVehiclesAsSupplierGoods() throws {
        for trade in GoodsUse.tradeIDs {
            let goods = Set(GoodsUse.plan(trade)?.weights.map(\.good.rawValue) ?? [])
            XCTAssertTrue(goods.isDisjoint(with: ["car", "van", "truck"]), trade)
        }
    }

    func testNonFoodTradesDoNotBuyCafeConsumables() throws {
        let kitchen: Set<String> = ["flour", "cheese", "oliveOil", "salmon", "meat"]
        for trade in ["gym", "pets", "pcbang", "photo", "cardealer"] {
            let goods = Set(GoodsUse.plan(trade)?.weights.map(\.good.rawValue) ?? [])
            XCTAssertTrue(goods.isDisjoint(with: kitchen.subtracting(trade == "pets" ? ["meat"] : [])), trade)
        }
    }
}
