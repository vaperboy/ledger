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

    func testEveryGoodsTradeHasSellersAndTheFallbackIsWholesale() throws {
        let cat = try TradeCatalog.bundled()
        for id in cat.order {
            guard let stock = SupplyMap.stockLine(id) else { continue }
            XCTAssertFalse(SupplyMap.suppliers(line: stock.line, buyer: id).isEmpty, "\(id) sells goods, so its stock line has a supplying trade")
        }
        var e = try ChainsTests.engine("NO", seed: 11)
        let id = ChainsTests.start(&e, "cafe")
        ChainsTests.season(&e, id)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
        }
        ChainsTests.play(&e, days: 5 * 7)
        let co = try XCTUnwrap(e.state.company(id))
        let v = try XCTUnwrap(Suppliers.goodsVendor(e.state, company: co, data: e.data), "goods are never sold without a supplier")
        XCTAssertTrue(v.isStandard)
        XCTAssertEqual(v.name, Wholesale.name)
        XCTAssertTrue(v.owner.isEmpty)
    }
}
