import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class SellerRosterTests: XCTestCase {
    private func fillIns(_ n: Int) -> [(id: String, isCurrent: Bool)] { (0..<n).map { (id: "f\($0)", isCurrent: false) } }

    func testALineAlwaysShowsFourToSixSellers() {
        var seen = Set<Int>()
        for line in SupplyMap.allLines.map({ $0.id }) {
            for day in 0..<60 {
                let target = Suppliers.sellerTarget(line: line, day: day)
                XCTAssertTrue((4...6).contains(target), "\(line) day \(day)")
                XCTAssertEqual(target, Suppliers.sellerTarget(line: line, day: day), "steady within a day")
                seen.insert(target)
                for real in 0...8 {
                    let total = real + Suppliers.shownFillIns(fillIns(6), target: target, real: real).count
                    XCTAssertGreaterThanOrEqual(total, min(target, max(real, 4)), "\(line) day \(day) real \(real)")
                    XCTAssertLessThanOrEqual(total, max(real, 6))
                }
            }
        }
        XCTAssertEqual(seen, [4, 5, 6], "the count differs between lines and days")
    }

    func testFillInsStepAsideAsRealListingsAppear() {
        let pool = fillIns(6)
        XCTAssertEqual(Suppliers.shownFillIns(pool, target: 5, real: 0).count, 5)
        XCTAssertEqual(Suppliers.shownFillIns(pool, target: 5, real: 2), ["f0", "f1", "f2"])
        XCTAssertEqual(Suppliers.shownFillIns(pool, target: 5, real: 4), ["f0"])
        XCTAssertTrue(Suppliers.shownFillIns(pool, target: 5, real: 5).isEmpty)
        XCTAssertTrue(Suppliers.shownFillIns(pool, target: 4, real: 40).isEmpty)
        var inUse = pool
        inUse[4].isCurrent = true
        XCTAssertEqual(Suppliers.shownFillIns(inUse, target: 5, real: 5), ["f4"], "a fill-in you buy from does not vanish")
    }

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

    func testEveryGoodsTradeHasSellersAndTheFallbackIsAPlayerCompany() throws {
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
        XCTAssertFalse(v.owner.isEmpty)
        XCTAssertFalse(v.ownerCode.isEmpty)
        XCTAssertEqual(e.defaultSellerName(companyID: id, line: nil), try XCTUnwrap(Suppliers.lineSuppliers(e.state, company: co, line: try XCTUnwrap(SupplyMap.stockLine("cafe")).line, data: e.data).first?.name))
        for bad in ["market", "standard", "wholesale market"] { XCTAssertFalse(v.name.lowercased().contains(bad), v.name) }
    }
}
