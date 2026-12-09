import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class SourcingContractsTests: XCTestCase {
    func testContractFeedsDemandIsInvoicedLaterAndTheBooksBalance() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 12 * 7)
        let before = try XCTUnwrap(e.state.company(id))
        try XCTSkipUnless(before.value("lastW")["units"].double > 0, "the cafe did not trade in the test run")
        let terms = VolumeContracts.Terms(name: "Office catering", customer: "Test Offices", units: 3, discount: 0.1, weeks: 13, paymentWeeks: 4, reliability: 0.95)
        let cid = try XCTUnwrap(e.signContract(companyID: id, terms: terms))
        XCTAssertEqual(e.volumeContracts(companyID: id).first?.customer, "Test Offices")
        XCTAssertEqual(e.contractLoad(companyID: id).units, 3, accuracy: 1e-9)
        let revBefore = before.activity.total["rev"] ?? 0
        ScenarioTests.play(&e, days: 2 * 7)
        let after = try XCTUnwrap(e.state.company(id))
        XCTAssertGreaterThan(after.activity.total["rev"] ?? 0, revBefore)
        XCTAssertGreaterThan(after.value("lastW")["D"].double, 0)
        if (e.data.catalog["cafe"]?.businessShare ?? 1) < 1 {
            XCTAssertTrue(e.state.bills.receivables(of: id).contains { $0.int("ct") == cid }, "the contract's money should be invoiced")
        }
        let d = try XCTUnwrap(e.contractDetail(companyID: id, contractID: cid))
        XCTAssertGreaterThan(d.price, 0)
        XCTAssertGreaterThan(d.weeksLeft, 0)
        ScenarioTests.play(&e, days: 8 * 7)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        let cash0 = try e.state.cash
        if e.volumeContracts(companyID: id).contains(where: { $0.id == cid }) {
            XCTAssertTrue(e.endContract(companyID: id, contractID: cid))
            XCTAssertFalse(e.volumeContracts(companyID: id).contains { $0.id == cid })
            XCTAssertLessThan(try e.state.cash, cash0)
        }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

}
