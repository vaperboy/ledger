import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class GroupSupplierRuleTests: XCTestCase {
    func testOneSharedSupplierReachesEveryCompanyAndACompanyCanKeepItsOwn() throws {
        var e = try ChainsTests.engine()
        let a = ChainsTests.start(&e, "restaurant", name: "Grill A")
        let b = ChainsTests.start(&e, "restaurant", name: "Grill B")
        let cleaning = ChainsTests.start(&e, "cleaning")
        ChainsTests.play(&e, days: 8 * 7)
        e.update { s, _, _ in
            s.companies[s.companyIndex(cleaning)!].set("lastW", .object(["units": 10, "rev": 1000, "cogs": 100, "D": 100, "cap": 5000, "util": 0.1]))
        }
        let rule = SupplierSwitch.ownCompany(cleaning, mode: "c10")

        let plan = e.setGroupSupplier(input: "clean", to: rule)
        XCTAssertEqual(plan.lines.count, 2)
        XCTAssertEqual(e.supplyLink(buyer: a, kind: "clean")?.supplierID, cleaning)
        XCTAssertEqual(e.supplyLink(buyer: b, kind: "clean")?.supplierID, cleaning)
        XCTAssertEqual(e.groupSupplierRule(input: "clean")?.plan.lines.count, 2)

        XCTAssertEqual(e.setSupplierKeepsOwn(companyID: b, input: "clean", own: true), .applied)
        XCTAssertTrue(e.groupSupplierKeepsOwn(companyID: b, input: "clean"))
        XCTAssertEqual(e.groupSupplierRule(input: "clean")?.plan.lines.count, 1)
        XCTAssertEqual(e.groupSupplierRule(input: "clean")?.keepingOwn, 1)

        XCTAssertEqual(e.setSupplierKeepsOwn(companyID: b, input: "clean", own: false), .applied)
        XCTAssertFalse(e.groupSupplierKeepsOwn(companyID: b, input: "clean"))

        XCTAssertEqual(e.releaseGroupSupplier(input: "clean"), .applied)
        XCTAssertNil(e.groupSupplierRule(input: "clean"))
        XCTAssertEqual(e.supplyLink(buyer: a, kind: "clean")?.supplierID, cleaning, "releasing keeps the suppliers they have")
    }
}
