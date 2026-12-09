import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class IntercompanyTaxTests: XCTestCase {
    private func setup(buyerRegistered: Bool, country: String = "NO") throws -> (GameEngine, buyer: Int, supplier: Int) {
        var e = try ChainsTests.engine(country)
        let hotel = ChainsTests.start(&e, "hotel")
        let cleaning = ChainsTests.start(&e, "cleaning")
        for _ in 0..<40 where [hotel, cleaning].contains(where: { e.state.company($0)?.status != .open }) {
            e.update { s, d, _ in
                for id in [hotel, cleaning] { guard let co = s.company(id), let bd = d.catalog[co.type] else { continue }
                    for doc in Documents.needed(co, bd, World(state: s, data: d)) { _ = Documents.apply(doc, companyID: id, state: &s, data: d) } }
            }
            ChainsTests.play(&e, days: 7)
        }
        e.update { s, _, _ in
            for (id, rev) in [(cleaning, 2_000_000_000.0), (hotel, buyerRegistered ? 2_000_000_000.0 : 1_000.0)] {
                let i = s.companyIndex(id)!
                s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: rev, profit: 0, retained: 0) }
                var lw = s.companies[i].value("lastW"); lw["rev"] = .number(max(lw["rev"].double, 5_000_000)); lw["cap"] = .number(1_000_000); s.companies[i].set("lastW", lw)
            }
        }
        XCTAssertEqual(e.switchSupplier(companyID: hotel, input: "clean", to: .ownCompany(cleaning, mode: "mkt")), .ok)
        return (e, hotel, cleaning)
    }

    private func settleOnce(_ e: inout GameEngine, hotel: Int, cleaning: Int) -> (cashSupplier: Double, cashBuyer: Double, revenueBooked: Double) {
        var out = (0.0, 0.0, 0.0)
        e.update { s, d, _ in
            let c0 = (s.businessFlow(cleaning), s.businessFlow(hotel))
            let r0 = s.company(cleaning)!.activity.week["rev"] ?? 0
            IntercompanySupply.weekly(&s, data: d)
            out = (s.businessFlow(cleaning) - c0.0, s.businessFlow(hotel) - c0.1,
                   (s.company(cleaning)!.activity.week["rev"] ?? 0) - r0)
        }
        return out
    }

    func testTransferBetweenOwnCompaniesBooksTheSaleWithoutTax() throws {
        var (e, hotel, cleaning) = try setup(buyerRegistered: true)
        let r = settleOnce(&e, hotel: hotel, cleaning: cleaning)
        XCTAssertGreaterThan(r.revenueBooked, 0, "a sale was booked")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testNothingCarriesVat() throws {
        var e = try ChainsTests.engine("NO", seed: 5)
        let hotel = ChainsTests.start(&e, "hotel")
        let cleaning = ChainsTests.start(&e, "cleaning")
        ChainsTests.play(&e, days: 70)
        _ = e.switchSupplier(companyID: hotel, input: "clean", to: .ownCompany(cleaning, mode: "c10"))
        ChainsTests.play(&e, days: 200)
        for co in e.state.companies {
            XCTAssertEqual(co.num("vatAcc"), 0, "\(co.name) holds no VAT account")
            XCTAssertEqual(co.num("vatOver"), 0)
            XCTAssertFalse(AccountingLedger.rows(e.state, businessID: co.id).contains { $0.label.contains("VAT") }, "\(co.name) has no VAT line")
        }
        XCTAssertFalse(e.state.inbox.contains { $0.title.contains("VAT") || $0.body.contains("VAT") }, "no VAT message")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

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
