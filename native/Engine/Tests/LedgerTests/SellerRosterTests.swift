import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class SellerRosterTests: XCTestCase {
    func testOwnCompanyShowsOnceHoweverManyWaysItCharges() {
        struct Row { var company: Int?; var name: String; var current: Bool; var open: Bool; var cost: Double }
        let rows = [Row(company: 7, name: "a-full", current: false, open: true, cost: 1.0), Row(company: nil, name: "other", current: false, open: true, cost: 1.0),
                    Row(company: 7, name: "a-cost", current: false, open: true, cost: 0.9), Row(company: 7, name: "a-shut", current: false, open: false, cost: 0.5),
                    Row(company: 9, name: "b-now", current: true, open: true, cost: 1.2), Row(company: 9, name: "b-cheap", current: false, open: true, cost: 0.8)]
        let out = Suppliers.onePerCompany(rows, company: { $0.company }, isCurrent: { $0.current }, isOpen: { $0.open }, cost: { $0.cost })
        XCTAssertEqual(out.map { $0.pick.name }, ["a-cost", "b-now", "other"])
        XCTAssertEqual(out[0].modes.count, 2, "the other open ways stay as choices")
        XCTAssertEqual(out[2].modes.count, 0)
    }

    func testEveryGoodsTradeHasSellers() throws {
        let cat = try TradeCatalog.bundled()
        for id in cat.order {
            guard let stock = SupplyMap.stockLine(id) else { continue }
            XCTAssertFalse(SupplyMap.suppliers(line: stock.line, buyer: id).isEmpty, "\(id) sells goods, so its stock line has a supplying trade")
        }
    }
}
