import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class SupplierTermsTests: XCTestCase {

    private func chainOfRestaurants(_ e: inout GameEngine, stores: Int) throws -> (chain: Int, ids: [Int]) {
        let first = ChainsTests.start(&e, "restaurant")
        ChainsTests.season(&e, first)
        e.update { s, _, _ in if let i = s.companyIndex(first) { s.companies[i].set("mgr", 0) } }
        let chain = try XCTUnwrap(e.makeChain(companyID: first, name: "Test Grill"))
        var ids = [first]
        for _ in 1..<stores {
            let id = ChainsTests.start(&e, "restaurant")
            e.joinChain(chainID: chain, companyID: id, rename: false)
            ids.append(id)
        }
        return (chain, ids)
    }

    private func spareCleaner(_ e: inout GameEngine) -> Int {
        let cleaning = ChainsTests.start(&e, "cleaning")
        ChainsTests.play(&e, days: 4 * 7)
        e.update { s, _, _ in
            s.companies[s.companyIndex(cleaning)!].set("lastW", .object(["units": 10, "rev": 1000, "cogs": 100, "D": 100, "cap": 5000, "util": 0.1]))
        }
        return cleaning
    }

    private func playUntilTrading(_ e: inout GameEngine, buyer: Int, _ others: Int...) {
        var extra = 0
        while extra < 20 * 7, !([buyer] + others).allSatisfy({ e.state.company($0)?.status == .open }) || (e.state.company(buyer)?.lastWeekRevenue ?? 0) <= 0 {
            ChainsTests.play(&e, days: 1); extra += 1
        }
    }

    private func setCash(_ e: inout GameEngine, _ id: Int, to v: Double) {
        e.update { s, _, _ in Ledger.set(&s, to: v) }
    }

    func testChainRuleSwitchesEveryStoreLocksThemAndReleases() throws {
        var e = try ChainsTests.engine()
        let (chain, ids) = try chainOfRestaurants(&e, stores: 3)
        let cleaning = spareCleaner(&e)
        let rule = SupplierSwitch.ownCompany(cleaning, mode: "c10")
        let plan = e.chainSupplierPlan(chainID: chain, input: "clean", to: rule)
        XCTAssertEqual(plan.lines.count, 3)
        XCTAssertTrue(plan.changing >= 1)
        let applied = e.setChainSupplier(chainID: chain, input: "clean", to: rule)
        XCTAssertEqual(applied.exceptions, 0, "\(applied.lines)")
        for id in ids { XCTAssertEqual(e.supplyLink(buyer: id, kind: "clean")?.supplierID, cleaning) }
        XCTAssertEqual(e.chainSupplierRules(chainID: chain).first?.providerName.isEmpty, false)
        let before = ids[1]
        XCTAssertEqual(e.switchSupplier(companyID: before, input: "clean", to: .outside), .governed)
        XCTAssertEqual(e.supplierInputs(companyID: before).first { $0.id == "clean" }?.governedBy != nil, true)
        e.releaseChainSupplier(chainID: chain, input: "clean")
        XCTAssertTrue(e.chainSupplierRules(chainID: chain).isEmpty)
        XCTAssertNil(e.state.rest["chains"]?.array.first?["rules"]["sup"].object.keys.first, "no key left behind")
        XCTAssertEqual(e.switchSupplier(companyID: before, input: "clean", to: .outside), .ok)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testFranchiseeIsNotForcedAndANewStoreFollowsTheRule() throws {
        var e = try ChainsTests.engine()
        let (chain, ids) = try chainOfRestaurants(&e, stores: 3)
        let cleaning = spareCleaner(&e)
        e.update { s, _, _ in s.companies[s.companyIndex(ids[2])!].set("franchise", .object(["fran": true, "brandName": "Brand"])) }
        let rule = SupplierSwitch.ownCompany(cleaning, mode: "c10")
        let plan = e.setChainSupplier(chainID: chain, input: "clean", to: rule)
        XCTAssertEqual(plan.lines.first { $0.storeID == ids[2] }?.free, true)
        XCTAssertEqual(e.supplyLink(buyer: ids[0], kind: "clean")?.supplierID, cleaning)
        XCTAssertNil(e.supplyLink(buyer: ids[2], kind: "clean"), "the franchised unit keeps deciding for itself")
        XCTAssertNil(e.supplierInputs(companyID: ids[2]).first { $0.id == "clean" }?.governedBy)
        let late = ChainsTests.start(&e, "restaurant")
        e.joinChain(chainID: chain, companyID: late, rename: false)
        XCTAssertEqual(e.supplyLink(buyer: late, kind: "clean")?.supplierID, cleaning)
        let other = ChainsTests.start(&e, "restaurant")
        XCTAssertNil(e.supplyLink(buyer: other, kind: "clean"))
        XCTAssertEqual(e.switchSupplier(companyID: other, input: "clean", to: .outside), .ok)
    }

    func testOwnProviderRuleReportsStoresThatCannotComply() throws {
        var e = try ChainsTests.engine()
        let first = ChainsTests.start(&e, "restaurant")
        ChainsTests.season(&e, first)
        e.update { s, _, _ in if let i = s.companyIndex(first) { s.companies[i].set("mgr", 0) } }
        let chain = try XCTUnwrap(e.makeChain(companyID: first, name: "Test Grill"))
        let second = ChainsTests.start(&e, "restaurant")
        e.joinChain(chainID: chain, companyID: second, rename: false)
        let cleaning = ChainsTests.start(&e, "cleaning")
        ChainsTests.play(&e, days: 10 * 7)
        e.update { s, _, _ in
            let i = s.companyIndex(cleaning)!
            s.companies[i].set("lastW", .object(["units": 10, "rev": 1000, "cogs": 100, "D": 100, "cap": 500, "util": 0.1]))
        }
        e.update { s, _, _ in
            for id in [first, second] { s.companies[s.companyIndex(id)!].set("lastW", .object(["units": 100, "rev": 400_000, "cogs": 100, "D": 100, "cap": 200, "util": 0.5])) }
        }
        let rule = SupplierSwitch.ownCompany(cleaning, mode: "c10")
        var plan = e.setChainSupplier(chainID: chain, input: "clean", to: rule)
        XCTAssertEqual(plan.exceptions, 0, "\(plan.lines)")
        XCTAssertEqual(e.supplyLink(buyer: first, kind: "clean")?.supplierID, cleaning)
        XCTAssertEqual(e.supplyLink(buyer: second, kind: "clean")?.supplierID, cleaning)
        e.releaseChainSupplier(chainID: chain, input: "clean")
        e.update { s, _, _ in
            s.rest["l27"] = .array([])
            let i = s.companyIndex(cleaning)!
            s.companies[i].set("lastW", .object(["units": 500, "rev": 1000, "cogs": 100, "D": 100, "cap": 500, "util": 1]))
        }
        plan = e.setChainSupplier(chainID: chain, input: "clean", to: rule)
        XCTAssertEqual(plan.exceptions, 2, "\(plan.lines)")
        XCTAssertTrue(plan.lines.allSatisfy { $0.reason?.contains("spare capacity") ?? false })
        XCTAssertNil(e.supplyLink(buyer: first, kind: "clean"))
        XCTAssertTrue(e.chainSupplierRules(chainID: chain).first?.plan.exceptions == 2, "the rule stands and shows who is outside it")
        e.update { s, _, _ in s.companies[s.companyIndex(cleaning)!].set("lastW", .object(["units": 10, "rev": 1000, "cogs": 100, "D": 100, "cap": 500, "util": 0.1])) }
        plan = e.setChainSupplier(chainID: chain, input: "clean", to: rule)
        XCTAssertEqual(plan.exceptions, 0)
        XCTAssertEqual(e.chainSupplierChoices(chainID: chain, input: "clean").first { $0.change == rule }?.using, 2)
    }

    func testOwnCompanyInvoiceIsPayableAndReceivableThenSettles() throws {
        var e = try ChainsTests.engine()
        let hotel = ChainsTests.start(&e, "hotel")
        let cleaning = ChainsTests.start(&e, "cleaning")
        ChainsTests.play(&e, days: 10 * 7)
        XCTAssertEqual(e.switchSupplier(companyID: hotel, input: "clean", to: .ownCompany(cleaning, mode: "mkt")), .ok)
        XCTAssertTrue(e.setSupplyPaymentTerms(companyID: hotel, input: "clean", term: "net30"))
        XCTAssertEqual(e.supplyLink(buyer: hotel, kind: "clean")?.termsID, "net30")
        XCTAssertEqual(e.supplierInputs(companyID: hotel).first { $0.id == "clean" }?.paymentTerms.first { $0.isCurrent }?.id, "net30")
        ChainsTests.play(&e, days: 3 * 7)
        let open = e.supplierInvoices(companyID: hotel)
        XCTAssertFalse(open.isEmpty)
        let owed = open.reduce(0) { $0 + $1.amount }
        XCTAssertEqual(e.state.bills.owed("inv", by: hotel), owed, accuracy: 1)
        let recv: Double = e.state.bills.receivables(of: cleaning).filter { $0.int("ic") != 0 }.reduce(0) { $0 + $1.amount }
        XCTAssertEqual(recv, owed, accuracy: 1, "the supplier holds exactly what the buyer owes")
        XCTAssertEqual(open.first?.providerName, e.state.company(cleaning)?.name)
        let rows = e.financeOverview(companyID: hotel).upcoming.filter { $0.title.hasPrefix("Invoice") }
        XCTAssertFalse(rows.isEmpty)
        XCTAssertEqual(rows.reduce(0) { $0 + $1.amount }, owed, accuracy: 1)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        ChainsTests.play(&e, days: 12 * 7)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        let later = e.supplierInvoices(companyID: hotel)
        XCTAssertTrue(later.allSatisfy { $0.dueWeek >= e.state.week - 1 }, "everything due was paid on time: \(later)")
        XCTAssertLessThanOrEqual(later.count, 7)
        XCTAssertEqual(e.state.bills.owed("inv", by: hotel), later.reduce(0) { $0 + $1.amount }, accuracy: 1)
        XCTAssertTrue(later.allSatisfy { $0.lateWeeks == 0 })
        XCTAssertTrue(e.setSupplyPaymentTerms(companyID: hotel, input: "clean", term: nil))
        XCTAssertNil(e.supplyLink(buyer: hotel, kind: "clean")?.termsID)
    }

    func testLateOwnInvoiceCarriesInterestOnBothBooksAndClearsWhenPaid() throws {
        var e = try ChainsTests.engine()
        let hotel = ChainsTests.start(&e, "hotel")
        let cleaning = ChainsTests.start(&e, "cleaning")
        ChainsTests.play(&e, days: 10 * 7)
        playUntilTrading(&e, buyer: hotel, cleaning)
        e.switchSupplier(companyID: hotel, input: "clean", to: .ownCompany(cleaning, mode: "mkt"))
        e.setSupplyPaymentTerms(companyID: hotel, input: "clean", term: "net14")
        ChainsTests.play(&e, days: 2 * 7)
        XCTAssertFalse(e.supplierInvoices(companyID: hotel).isEmpty)
        let intBuyer0 = e.state.company(hotel)?.activity.year["int"] ?? 0
        let intSupplier0 = e.state.company(cleaning)?.activity.year["int"] ?? 0
        for _ in 0..<(4 * 7) {
            setCash(&e, hotel, to: -50_000_000_000)
            ChainsTests.play(&e, days: 1)
        }
        let late = e.supplierInvoices(companyID: hotel).filter { $0.lateWeeks > 0 }
        XCTAssertFalse(late.isEmpty)
        XCTAssertGreaterThan(e.state.company(hotel)?.activity.year["int"] ?? 0, intBuyer0, "the buyer books the interest as a cost")
        XCTAssertGreaterThan(late.reduce(0) { $0 + $1.amount - $1.face }, 0, "late interest is added to what is owed")
        _ = intSupplier0
        XCTAssertEqual(e.state.bills.owed("inv", by: hotel), e.supplierInvoices(companyID: hotel).reduce(0) { $0 + $1.amount }, accuracy: 1)
        let heldBySupplier: Double = e.state.bills.receivables(of: cleaning).filter { $0.int("ic") != 0 }.reduce(0) { $0 + $1.amount }
        let stillOwed: Double = e.supplierInvoices(companyID: hotel).reduce(0) { $0 + $1.amount }
        XCTAssertEqual(heldBySupplier, stillOwed, accuracy: 1)
        setCash(&e, hotel, to: 50_000_000_000)
        ChainsTests.play(&e, days: 2 * 7)
        XCTAssertTrue(e.supplierInvoices(companyID: hotel).allSatisfy { $0.lateWeeks == 0 })
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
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
        var e = try ChainsTests.engine()
        let owner = ChainsTests.start(&e, "hardware")
        ChainsTests.play(&e, days: 6 * 7)
        e.update { s, _, _ in
            let o = s.companyIndex(owner)!
            s.companies[o].set("accts", .array([.object(["id": 9101, "name": "Slow Payers Ltd", "f": 0.3, "rel": 0, "w0": .number(Double(s.week)), "disc": 0, "t": "cleaning"])]))
        }
        let cash0 = try e.state.cash
        ChainsTests.play(&e, days: 20 * 7)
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

    func testSavedGameKeepsInvoicesTermsAndRules() throws {
        var e = try ChainsTests.engine()
        let hotel = ChainsTests.start(&e, "hotel")
        let cleaning = ChainsTests.start(&e, "cleaning")
        ChainsTests.play(&e, days: 8 * 7)
        playUntilTrading(&e, buyer: hotel, cleaning)
        e.switchSupplier(companyID: hotel, input: "clean", to: .ownCompany(cleaning, mode: "mkt"))
        e.setSupplyPaymentTerms(companyID: hotel, input: "clean", term: "net30")
        ChainsTests.play(&e, days: 3 * 7)
        XCTAssertFalse(e.supplierInvoices(companyID: hotel).isEmpty)
        let data = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(SupplyTerms.invoices(back, buyer: hotel), e.supplierInvoices(companyID: hotel))
        XCTAssertEqual(back.bills, e.state.bills)
        XCTAssertEqual(back.bills.owed("inv", by: hotel), e.state.bills.owed("inv", by: hotel))
        XCTAssertEqual(IntercompanySupply.link(back, buyer: hotel, kind: "clean")?.termsID, "net30")
        XCTAssertEqual(try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(back)), try JSONDecoder().decode(JSONValue.self, from: data))
    }

    func testNewKeysAreWrittenOnlyWhenSet() throws {
        var e = try ChainsTests.engine()
        let cafe = ChainsTests.start(&e, "cafe")
        ChainsTests.play(&e, days: 12 * 7)
        let co = try XCTUnwrap(e.state.company(cafe))
        for key in ["pterm", "lt", "sdl", "supCutI", "supCutB"] { XCTAssertNil(co.raw[key], key) }
        XCTAssertNil(e.state.rest["sinv"])
        XCTAssertEqual(e.state.bills.owed("inv", by: cafe), 0)
        XCTAssertNil(co.raw["neg"])
    }

    private func runYear(seed: Int, terms: Bool) throws -> (cash: Double, gaps: Int, invoices: Int, owed: Double, late: Int) {
        var e = try ChainsTests.engine("NO", seed: seed)
        let hotel = ChainsTests.start(&e, "hotel")
        let cleaning = ChainsTests.start(&e, "cleaning")
        ChainsTests.play(&e, days: 8 * 7)
        if terms {
            e.switchSupplier(companyID: hotel, input: "clean", to: .ownCompany(cleaning, mode: "c10"))
            e.setSupplyPaymentTerms(companyID: hotel, input: "clean", term: "net30")
        }
        ChainsTests.play(&e, days: 52 * 7)
        let all = e.state.companies.filter { $0.status.isLive }
        let inv = SupplyTerms.invoices(e.state)
        return (e.state.cash, Ledger.gaps(e.state).count, inv.count, inv.reduce(0) { $0 + $1.amount }, inv.filter { $0.lateWeeks > 0 }.count)
    }

    func testPlayAYearOnTermsAcrossSeedsCashAndBillsBehave() throws {
        var lines: [String] = []
        for seed in [3, 11, 29, 47] {
            let on = try runYear(seed: seed, terms: true)
            let off = try runYear(seed: seed, terms: false)
            lines.append("seed \(seed): on cash=\(Int(on.cash)) invoices=\(on.invoices) owed=\(Int(on.owed)) late=\(on.late) | off cash=\(Int(off.cash)) invoices=\(off.invoices)")
            XCTAssertEqual(on.gaps, 0, lines.last!)
            XCTAssertEqual(off.gaps, 0)
            XCTAssertEqual(off.invoices, 0)
            XCTAssertLessThanOrEqual(on.invoices, 14, "open invoices stay at a few weeks of supply, no unbounded growth: " + lines.last!)
            XCTAssertEqual(on.late, 0, "companies with cash pay on time: " + lines.last!)
            XCTAssertTrue(on.cash.isFinite && off.cash.isFinite)
            let again = try runYear(seed: seed, terms: true)
            XCTAssertEqual(again.cash, on.cash, accuracy: 0.5, "deterministic")
            XCTAssertEqual(again.invoices, on.invoices)
        }
        print(lines.joined(separator: "\n"))
    }
}
