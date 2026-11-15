import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class GroupSupplierRuleTests: XCTestCase {
    func testOneSharedGoodsSupplierReachesEveryCompanyAndACompanyCanKeepItsOwn() throws {
        var e = try ChainsTests.engine()
        let a = ChainsTests.start(&e, "cafe", name: "Cafe A")
        let b = ChainsTests.start(&e, "cafe", name: "Cafe B")
        ChainsTests.play(&e, days: 8 * 7)
        let vendors = try XCTUnwrap(e.supplierInputs(companyID: a).first { $0.id == "goods" }).options.filter { $0.kind == .outsideVendor }
        let pick = try XCTUnwrap(vendors.first { $0.vendorID != e.currentGoodsSupplier(companyID: a)?.id })
        let id = try XCTUnwrap(pick.vendorID)

        let plan = e.setGroupSupplier(input: "goods", to: .goodsVendor(id))
        XCTAssertEqual(plan.lines.count, 2)
        XCTAssertEqual(e.currentGoodsSupplier(companyID: a)?.id, id)
        XCTAssertEqual(e.currentGoodsSupplier(companyID: b)?.id, id)
        XCTAssertEqual(e.groupSupplierRule(input: "goods")?.plan.lines.count, 2)

        XCTAssertEqual(e.setSupplierKeepsOwn(companyID: b, input: "goods", own: true), .applied)
        XCTAssertTrue(e.groupSupplierKeepsOwn(companyID: b, input: "goods"))
        XCTAssertEqual(e.groupSupplierRule(input: "goods")?.plan.lines.count, 1)
        XCTAssertEqual(e.groupSupplierRule(input: "goods")?.keepingOwn, 1)

        XCTAssertEqual(e.setSupplierKeepsOwn(companyID: b, input: "goods", own: false), .applied)
        XCTAssertFalse(e.groupSupplierKeepsOwn(companyID: b, input: "goods"))

        XCTAssertEqual(e.releaseGroupSupplier(input: "goods"), .applied)
        XCTAssertNil(e.groupSupplierRule(input: "goods"))
        XCTAssertEqual(e.currentGoodsSupplier(companyID: a)?.id, id, "releasing keeps the suppliers they have")
    }
}
