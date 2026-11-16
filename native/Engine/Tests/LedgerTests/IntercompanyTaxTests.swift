import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

/// A sale between two of your companies carries no tax of its own: the supplier's revenue and the buyer's cost are the same amount,
/// and the books of both balance over a year of invoices.
final class IntercompanyTaxTests: XCTestCase {
    func testPaidOnInvoiceTheBooksBalanceOverAYear() throws {
        for seed in [5, 17] {
            var e = try ChainsTests.engine("NO", seed: seed)
            let hotel = ChainsTests.start(&e, "hotel")
            let cleaning = ChainsTests.start(&e, "cleaning")
            ChainsTests.play(&e, days: 70)
            _ = e.switchSupplier(companyID: hotel, input: "clean", to: .ownCompany(cleaning, mode: "c10"))
            _ = e.setSupplyPaymentTerms(companyID: hotel, input: "clean", term: "net14")
            ChainsTests.play(&e, days: 364)
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "seed \(seed): \(Ledger.gaps(e.state))")
            let owed = e.supplierInvoices(companyID: hotel).reduce(0) { $0 + $1.amount }
            XCTAssertTrue(owed.isFinite && owed >= 0)
            XCTAssertLessThan(e.supplierInvoices(companyID: hotel).count, 12, "invoices are paid, not piling up")
        }
    }
}
