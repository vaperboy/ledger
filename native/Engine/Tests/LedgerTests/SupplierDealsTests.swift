import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class SupplierDealsTests: XCTestCase {
    func testNextTierMatchesTheDiscountTable() {
        XCTAssertEqual(Suppliers.nextDiscountTier(0)?.discount, 0.01)
        XCTAssertEqual(Suppliers.nextDiscountTier(0)?.word, "Familiar")
        XCTAssertEqual(Suppliers.nextDiscountTier(0)?.from, 22)
        XCTAssertEqual(Suppliers.nextDiscountTier(40)?.discount, 0.05)
        XCTAssertNil(Suppliers.nextDiscountTier(100))
    }



    func testALineWithNoSupplierSaysSoAndOffersNoWholesaleRow() throws {
        var e = try ScenarioTests.engine()
        let cafe = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 8 * 7)
        let rows = e.supplyLines(companyID: cafe).flatMap { $0.rows }
        let food = try XCTUnwrap(rows.first { $0.id == "food" })
        XCTAssertEqual(food.current, "No supplier yet")
        XCTAssertTrue(try XCTUnwrap(food.now).isNone)
        XCTAssertFalse(rows.flatMap { $0.offers }.contains { $0.name.lowercased().contains("wholesale") || $0.detail.lowercased().contains("wholesale") })
        XCTAssertEqual(e.switchSupplier(companyID: cafe, input: "goods", to: .outside), .notAllowed)
    }

    func testBusinessCustomerNeedsARelationshipAndRepairChoiceWorks() throws {
        var e = try ScenarioTests.engine()
        let buyer = ScenarioTests.start(&e, "cafe")
        let owner = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 8 * 7)
        e.update { s, _, _ in
            let o = s.companyIndex(owner)!
            s.companies[o].set("accts", .array([
                .object(["id": 9001, "name": "Bright Cleaners", "f": 0.1, "rel": 40, "w0": .number(Double(s.week)), "disc": 0, "t": "cleaning"]),
                .object(["id": 9002, "name": "Stranger Cleaners", "f": 0.1, "rel": 10, "w0": .number(Double(s.week)), "disc": 0, "t": "cleaning"]),
            ]))
        }
        let clean = try XCTUnwrap(e.supplierInputs(companyID: buyer).first { $0.id == "clean" })
        XCTAssertFalse(clean.options.contains { $0.kind == .businessCustomer }, "business customers are not offered as suppliers")
        XCTAssertEqual(e.switchSupplier(companyID: buyer, input: "clean", to: .businessCustomer(9002)), .notKnownWell)
        XCTAssertEqual(e.switchSupplier(companyID: buyer, input: "clean", to: .businessCustomer(9001)), .ok)
        XCTAssertEqual(try XCTUnwrap(e.supplierInputs(companyID: buyer).first { $0.id == "clean" }).current?.kind, .businessCustomer, "a deal already running still shows")
        XCTAssertEqual(e.switchSupplier(companyID: buyer, input: "clean", to: .outside), .ok)
        XCTAssertNil(e.accountSupplyLink(buyer: buyer, kind: "clean"))
    }
}
