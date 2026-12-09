import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class SupplierTermsTests: XCTestCase {

    private func spareCleaner(_ e: inout GameEngine) -> Int {
        let cleaning = ScenarioTests.start(&e, "cleaning")
        ScenarioTests.play(&e, days: 4 * 7)
        e.update { s, _, _ in
            s.companies[s.companyIndex(cleaning)!].set("lastW", .object(["units": 10, "rev": 1000, "cogs": 100, "D": 100, "cap": 5000, "util": 0.1]))
        }
        return cleaning
    }

    private func playUntilTrading(_ e: inout GameEngine, buyer: Int, _ others: Int...) {
        var extra = 0
        while extra < 20 * 7, !([buyer] + others).allSatisfy({ e.state.company($0)?.status == .open }) || (e.state.company(buyer)?.lastWeekRevenue ?? 0) <= 0 {
            ScenarioTests.play(&e, days: 1); extra += 1
        }
    }

    private func setCash(_ e: inout GameEngine, _ id: Int, to v: Double) {
        e.update { s, _, _ in Ledger.set(&s, to: v) }
    }






    func testCountryRuleSetsTheLateRateAndTheDefaultIsTheGamesOwn() throws {
        let book = try CountryBook.bundled()
        let uk = try XCTUnwrap(book["UK"])
        XCTAssertEqual(SupplyTerms.lateMonthlyRate(country: uk, policyRate: 0.05), 0.02, accuracy: 1e-12, "no rule in the data: the game's default")
        var pack = uk.pack
        pack["commerce"] = .object(["latePayment": .object(["margin": 0.08])])
        let withRule = Country(pack: pack)
        XCTAssertEqual(SupplyTerms.lateAnnualRate(country: withRule, policyRate: 0.04), 0.12, accuracy: 1e-12)
        pack["commerce"] = .object(["latePayment": .object(["annual": 0.05])])
        XCTAssertEqual(SupplyTerms.lateAnnualRate(country: Country(pack: pack), policyRate: 0.04), 0.05, accuracy: 1e-12)
    }

    func testBusinessCustomerWhoPaysLatePutsTheMoneyInReceivables() throws {
        var e = try ScenarioTests.engine()
        let owner = ScenarioTests.start(&e, "hardware")
        ScenarioTests.play(&e, days: 6 * 7)
        e.update { s, _, _ in
            let o = s.companyIndex(owner)!
            s.companies[o].set("accts", .array([.object(["id": 9101, "name": "Slow Payers Ltd", "f": 0.3, "rel": 0, "w0": .number(Double(s.week)), "disc": 0, "t": "cleaning"])]))
        }
        let cash0 = try e.state.cash
        ScenarioTests.play(&e, days: 20 * 7)
        let co = try XCTUnwrap(e.state.company(owner))
        let theirs = e.state.bills.receivables(of: owner).filter { $0.int("ac") == 9101 }
        XCTAssertFalse(theirs.isEmpty, "the customer's orders are invoiced, not paid at the till")
        XCTAssertGreaterThan(theirs.reduce(0) { $0 + $1.amount }, 0)
        let account = try XCTUnwrap(KeyAccounts.accounts(co, bills: e.state.bills).first { $0.id == 9101 })
        XCTAssertGreaterThan(account.totalPaid, 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        _ = cash0
        let lateOnes = (co.value("accts").array.first?["lc"].double ?? 0) + (co.value("accts").array.first?["lw"].double ?? 0)
        let anyLate = lateOnes > 0 || theirs.contains { $0.int("ld") > 0 }
        XCTAssertTrue(anyLate, "a new customer paid at least once late in 20 weeks")
    }



}
