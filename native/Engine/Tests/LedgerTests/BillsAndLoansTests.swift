import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class BillsAndLoansTests: XCTestCase {
    private func cafe(seed: Int = 7) throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else {
            XCTFail("cafe could not be started"); throw SetupFailure("no cafe")
        }
        return (e, id)
    }

    private func drain(_ s: inout GameState, _ id: Int, _ ctx: FinanceContext) {
        let i = s.companyIndex(id)!
        let room = ctx.overdraftRoom(s.companies[i], s)
        Ledger.moveRaw(&s, -(s.cash + room), businessID: id)
    }

    private func flow(_ s: GameState, _ id: Int) -> Double { s.businessFlow(id) }

    private func fund(_ s: inout GameState, _ id: Int, _ amount: Double) {
        Ledger.moveRaw(&s, amount - s.cash, businessID: id)
    }

    func testMissedSupplierBillsCarryLateInterestAndCutOffSuppliers() throws {
        var (e, id) = try cafe(seed: 21)
        e.update { s, _, _ in s.week = max(s.week, 30) }
        var cash0 = 0.0
        e.update { s, _, ctx in
            drain(&s, id, ctx)
            let i = s.companyIndex(id)!
            s.bills.replaceOwed(by: s.companies[i].id, with: ["other": 5_000_000])
            cash0 = s.cash
            let t = Payday.dayNumber(week: s.week, day: s.day)
            _ = Payday.payBills(&s, i, today: t, context: ctx)
        }
        var co = try XCTUnwrap(e.state.company(id))
        var t = Payday.dayNumber(week: e.state.week, day: e.state.day)
        XCTAssertEqual(e.state.cash, cash0, accuracy: 1, "nothing could be paid")
        XCTAssertEqual(e.state.bills.owed("other", by: co.id), 5_000_000, accuracy: 1, "no fee on the first miss")
        XCTAssertEqual(Payday.config(co, today: t).arrears["other"] ?? 0, 5_000_000, accuracy: 1)
        XCTAssertEqual(co.int("supCut"), 0)

        e.update { s, _, ctx in
            let i = s.companyIndex(id)!
            _ = Payday.payBills(&s, i, today: t, context: ctx)
        }
        co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(e.state.bills.owed("other", by: co.id), 5_100_000, accuracy: 2, "2 % late interest on the 5 000 000 left over")
        XCTAssertGreaterThan(co.activity.year["int"] ?? 0, 0)
        XCTAssertEqual(co.int("supCut"), 1, "second miss: stock only against cash")
        XCTAssertTrue(e.state.feedLines.contains { $0.text.hasPrefix("Late fees") }, "late fees are a report line, not a message")

        e.update { s, _, ctx in
            let i = s.companyIndex(id)!
            _ = Payday.payBills(&s, i, today: t, context: ctx)
        }
        co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.int("supCut"), 2, "third miss: no stock at all")

        e.update { s, _, ctx in
            fund(&s, id, 50_000_000)
            let i = s.companyIndex(id)!
            _ = Payday.payBills(&s, i, today: t, context: ctx)
        }
        co = try XCTUnwrap(e.state.company(id))
        t = Payday.dayNumber(week: e.state.week, day: e.state.day)
        XCTAssertLessThan(e.state.bills.owed("other", by: co.id), 1)
        XCTAssertEqual(co.int("supCut"), 0)
        XCTAssertEqual(Payday.config(co, today: t).billShortMonths, 0)
        XCTAssertTrue(e.state.inbox.contains { $0.title.hasPrefix("Suppliers deliver normally") })
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testOldSaveWithoutArrearsLoads() throws {
        let cfg = Payday.PayrollConfig(json: .object(["day": 25, "pm": 3, "bs": 1]))
        XCTAssertTrue(cfg.arrears.isEmpty)
        XCTAssertEqual(Payday.PayrollConfig(json: cfg.json).billShortMonths, 1)
        var withArrears = cfg
        withArrears.arrears["rent"] = 120
        XCTAssertEqual(Payday.PayrollConfig(json: withArrears.json).arrears["rent"], 120)
    }

    func testLandlordIsPaidWhenTenantPaysNotWeekly() throws {
        var (e, tenant) = try cafe(seed: 31)
        guard case .success(let landlord) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else {
            throw SetupFailure("no second company")
        }
        e.update { s, data, ctx in
            let ti = s.companyIndex(tenant)!, li = s.companyIndex(landlord)!
            s.companies[li].status = .open
            s.companies[ti].set("prem", .object(["kind": "office", "m2": 50, "rent": 52_000, "owned": false, "val": 0, "loan": 0]))
            s.companies[ti].set("landlord", .object(["co": .number(Double(landlord)), "pid": 999]))
            s.bills.replaceOwed(by: s.companies[ti].id, with: [:])
            fund(&s, tenant, 50_000_000)
            let landlordCash = flow(s, landlord)
            for _ in 0..<4 { CompanyCosts.rent(&s, companyIndex: ti, data: data) }
            XCTAssertEqual(flow(s, landlord), landlordCash, accuracy: 0.5, "rent accrued, nothing received yet")
            let owed = s.bills.owed("rent", by: s.companies[ti].id)
            XCTAssertGreaterThan(owed, 0)
            let tenantCash = flow(s, tenant), account = s.cash
            let t = Payday.dayNumber(week: s.week, day: s.day)
            _ = Payday.payBills(&s, ti, today: t, context: ctx)
            let paid = tenantCash - flow(s, tenant)
            XCTAssertGreaterThanOrEqual(paid, owed - 1)
            XCTAssertEqual(flow(s, landlord) - landlordCash, owed * 0.97, accuracy: 2, "landlord gets 97 % of what was paid, in the same month")
            XCTAssertEqual(account - s.cash, paid - (flow(s, landlord) - landlordCash), accuracy: 0.5, "the account loses only what left the group")
        }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testLandlordGetsNothingWhileTenantCannotPay() throws {
        var (e, tenant) = try cafe(seed: 32)
        guard case .success(let landlord) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else {
            throw SetupFailure("no second company")
        }
        e.update { s, _, ctx in
            let ti = s.companyIndex(tenant)!, li = s.companyIndex(landlord)!
            s.companies[li].status = .open
            s.companies[ti].set("landlord", .object(["co": .number(Double(landlord)), "pid": 999]))
            drain(&s, tenant, ctx)
            s.bills.replaceOwed(by: s.companies[ti].id, with: ["rent": 2_000_000])
            let before = flow(s, landlord)
            _ = Payday.payBills(&s, ti, today: Payday.dayNumber(week: s.week, day: s.day), context: ctx)
            XCTAssertEqual(flow(s, landlord), before, accuracy: 0.5)
            XCTAssertEqual(s.bills.owed("rent", by: s.companies[ti].id), 2_000_000, accuracy: 1)
        }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    private func addLoan(_ s: inout GameState, balance: Double = 1_000_000, securedOnAssetsOf businessID: Int? = nil) -> Int {
        var l = Loan(raw: [:])
        l.id = s.makeID(); l.kind = businessID == nil ? "cons" : "secured"; l.name = "Loan"; l.balance = balance; l.originalAmount = balance
        l.margin = 0.04; l.termMonths = 60; l.startWeek = s.week; l.monthlyPayment = 25_000
        if let businessID {
            let ref = AssetRef(kind: .equipment, id: s.makeID())
            try? s.holdings.add(HoldingRecord(ref: ref, owner: s.playerOwner, usedBy: businessID, detail: ["line": .string("oven"), "rec": .object(["bv": .number(balance)])]))
            l.security = ref
        }
        s.loans.append(l)
        return l.id
    }

    func testInstalmentIsTakenFromTheOneAccountEvenWhenItIsEmpty() throws {
        var (e, _) = try cafe(seed: 41)
        var loanID = 0
        e.update { s, _, _ in
            loanID = addLoan(&s)
            Ledger.move(&s, -(s.cash + s.overdraftLimit * 2), why: "Test drain")
        }
        let creditBefore = e.state.credit
        let cashBefore = e.state.cash
        e.update { s, _, ctx in Banking.collectMonthlyInstalments(state: &s, context: ctx) }
        let l = try XCTUnwrap(e.state.loans.first { $0.id == loanID })
        XCTAssertLessThan(l.balance, 1_000_000, "the instalment is taken from the one account")
        XCTAssertLessThan(e.state.cash, cashBefore)
        XCTAssertLessThan(e.state.credit, creditBefore, "an instalment beyond the overdraft hurts the credit score")
        XCTAssertEqual(l.int("miss"), 0, "there is no per-loan miss ladder, only the player's grace period")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testWindingUpRepaysTheLoansOnItsAssetsAndLeavesTheRestOfTheBook() throws {
        var (e, id) = try cafe(seed: 44)
        var securedID = 0, plainID = 0
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            s.bills.replaceOwed(by: s.companies[i].id, with: ["other": 40_000])
            let things = CompanyFigures.assets(s.companies[i], in: s)
            securedID = addLoan(&s, balance: things * 10 + 1_000_000, securedOnAssetsOf: id)
            plainID = addLoan(&s, balance: 700_000)
        }
        let t = try XCTUnwrap(e.windUpTerms(companyID: id))
        XCTAssertNil(t.refusal, "the account covers what the sale of its things does not")
        XCTAssertGreaterThan(t.fromAccount, 0)
        XCTAssertEqual(t.toOwner, 0, "nothing is left for the owner while debts exceed the sale")
        XCTAssertTrue(e.windUpCompany(companyID: id))
        XCTAssertEqual(e.state.company(id)?.status, .sold)
        XCTAssertFalse(e.state.loans.contains { $0.id == securedID }, "the loan on its machines is repaid at closing, not carried on")
        XCTAssertNotNil(e.state.loans.first { $0.id == plainID }, "the player's own loan stays on the one loan book")
        XCTAssertEqual(e.state.bills.totalOwed(by: id), 0, accuracy: 0.5, "its bills are paid too")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testALoanAloneNeverBustsACompany() throws {
        var (e, id) = try cafe(seed: 61)
        e.update { s, data, _ in
            s.week += 60
            s.companies[s.companyIndex(id)!].status = .open
            let worth = Valuation.totalCompanyWorth(s, trades: data.catalog)
            _ = addLoan(&s, balance: worth * 3 + 1_000_000)
        }
        e.runFailureChecks()
        XCTAssertNotEqual(e.state.company(id)?.status, .bust, "the loan is the player's, so the company does not fail on it")
    }

    func testBankruptcyLeavesEveryLoanOnThePlayer() throws {
        var (e, id) = try cafe(seed: 42)
        var loanID = 0
        e.update { s, data, ctx in
            loanID = addLoan(&s)
            Failure.bankrupt(&s, companyIndex: s.companyIndex(id)!, reason: "cash", data: data, context: ctx)
        }
        XCTAssertEqual(e.state.company(id)?.status, .bust)
        XCTAssertNotNil(e.state.loans.first { $0.id == loanID })
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testPaidInstalmentIsUnchangedWhenCashAllows() throws {
        var (e, _) = try cafe(seed: 43)
        var loanID = 0
        e.update { s, _, _ in loanID = addLoan(&s) }
        let before = e.state.cash
        e.update { s, _, ctx in Banking.collectMonthlyInstalments(state: &s, context: ctx) }
        let l = try XCTUnwrap(e.state.loans.first { $0.id == loanID })
        XCTAssertEqual(l.int("miss"), 0)
        XCTAssertLessThan(l.balance, 1_000_000)
        XCTAssertLessThan(e.state.cash, before)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testLoanInterestIsTheCentralBankRatePlusTheMargin() throws {
        var (e, _) = try cafe(seed: 61)
        var loanID = 0
        e.update { s, _, _ in loanID = addLoan(&s) }
        let l = try XCTUnwrap(e.state.loans.first { $0.id == loanID })
        let policy = e.state.economy.policyRate
        let inst = Banking.instalment(of: l, state: e.state, context: e.context)
        XCTAssertEqual(inst.yearlyRate, policy + 0.04, accuracy: 1e-9)
        XCTAssertEqual(inst.interest, 1_000_000 * (policy + 0.04) / 12, accuracy: 1)
    }
}
