import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class OneAccountLimitedCompanyTests: XCTestCase {
    private func start(seed: Int = 17) throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 600_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { XCTFail("start"); throw SetupFailure("none") }
        _ = e.quickSetup(companyID: id); _ = e.openCompany(companyID: id)
        var days = 0
        while e.state.company(id)?.status != .open && days < 70 { _ = e.nextDay(); _ = e.openCompany(companyID: id); days += 1 }
        XCTAssertEqual(e.state.company(id)?.status, .open, "the test company opens")
        return (e, id)
    }

    private func addLoan(_ s: inout GameState, balance: Double, securedOnAssetsOf businessID: Int? = nil) -> Int {
        var l = Loan(raw: [:])
        l.id = 9001; l.kind = businessID == nil ? "cons" : "secured"; l.name = "Test loan"; l.balance = balance; l.originalAmount = balance
        l.monthlyPayment = 1000; l.termMonths = 36
        if let businessID {
            let ref = AssetRef(kind: .building, id: 9002)
            try? s.holdings.add(HoldingRecord(ref: ref, owner: s.playerOwner, usedBy: businessID, detail: ["value": .number(balance), "insured": .bool(true)]))
            l.security = ref
        }
        s.loans.append(l)
        return l.id
    }

    func testSaveHasNoSavingsBalanceAndNoLegalForm() throws {
        let (e, id) = try start()
        let json = try JSONDecoder().decode(JSONValue.self, from: try JSONEncoder().encode(e.state))
        XCTAssertTrue(json["sav"].isNull, "no savings balance is written")
        XCTAssertTrue(json["savFlow"].isNull)
        XCTAssertNil(e.state.company(id)?.raw["form"], "a company has no legal form field")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testPayDayIsThe15thOrTheFridayBefore() {
        for year in 2026...2031 {
            for month in 0..<12 {
                let d = Payday.payDate(year: year, month: month)
                let c = Payday.civil(d)
                XCTAssertEqual(c.month, month + 1, "stays in its month")
                XCTAssertTrue((13...15).contains(c.day), "\(year)-\(month + 1): \(c.day)")
                XCTAssertLessThan(Payday.weekday(d), 5, "never a weekend")
                let fifteenth = GameCalendar.daysFromCivil(year: year, month: month + 1, day: 15)
                if Payday.weekday(fifteenth) < 5 { XCTAssertEqual(d, fifteenth, "a weekday 15th is the pay day") }
            }
        }
    }

    func testAShortPayrollIsPaidBackWhenMoneyArrives() throws {
        var (e, id) = try start()
        e.update { s, data, ctx in
            guard let i = s.companyIndex(id) else { return }
            s.bills.add("wages", by: s.companies[i].id, 50_000_000_000)
            Ledger.set(&s, to: 10_000)
            let t = Payday.dayNumber(week: s.week, day: s.day)
            Payday.runPayroll(&s, i, today: t, data: data, context: ctx)
            XCTAssertGreaterThan(s.bills.owed("wages", by: s.companies[i].id), 1, "not paid in full")
            XCTAssertNotNil(Payday.config(s.companies[i], today: t).lateSince)
            Ledger.set(&s, to: 60_000_000_000)
            Payday.backPay(&s, i, today: t)
            XCTAssertLessThan(s.bills.owed("wages", by: s.companies[i].id), 1, "paid back")
            XCTAssertNil(Payday.config(s.companies[i], today: t).lateSince)
        }
    }

    func testWageIsTaxedAndTheYearEndNeverRefundsMoreThanWasWithheld() throws {
        var (e, _) = try start()
        e.update { s, _, ctx in
            s.tax = PersonalTaxYear(raw: ["wage": 0, "ytdDiv": 0, "withheld": 5_000, "gain": 0, "int": 0, "shield": 0])
            let b = PersonalFinance.breakdown(s, context: ctx, netWorth: 0, ownedCompanyValue: 0)
            XCTAssertGreaterThanOrEqual(b.incomeDue, -5_000, "a refund is at most what was withheld")
            s.tax.salary = 60_000
            let tax = Taxes.personalIncomeTax(60_000, in: ctx.homeCountry(s))
            XCTAssertEqual(PersonalFinance.breakdown(s, context: ctx, netWorth: 0, ownedCompanyValue: 0).incomeTax, tax, accuracy: 0.01)
        }
    }

    func testNoCompanyOwesTaxOfItsOwnAndThePlayerPaysOneTaxOnAllProfit() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 11)
        e.update { s, data, ctx in
            Ledger.move(&s, 900_000_000, why: "Test funds")
            guard case .success(let first) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx),
                  case .success(let second) = CompanySetup.create(&s, tradeID: "bakery", cityID: s.player.cityID, data: data, context: ctx) else { return XCTFail("start") }
            for id in [first, second] { s.companies[s.companyIndex(id)!].status = .open }
            let rate = ctx.homeCountry(s).profitTax
            for _ in 0..<12 {
                for i in s.companies.indices {
                    var b = s.companies[i].activity
                    b.month = ["rev": 500_000]
                    s.companies[i].activity = b
                    s.books.add("rev", 500_000)
                }
                MonthEnd.closeMonth(&s, data: data, context: ctx)
            }
            XCTAssertEqual(s.tax.withheld, 12_000_000 * rate, accuracy: 2, "one tax on the profit of both companies")
            for id in [first, second] { XCTAssertEqual(s.bills.owed("tax", by: id), 0) }
        }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testBillsAreSettledBeforeTheOwnerGetsAnythingBack() throws {
        var (e, id) = try start()
        var cashBefore = 0.0
        e.update { s, data, ctx in
            let i = s.companyIndex(id)!
            s.companies[i].activity.retained = 0
            let value = CompanyFigures.assets(s.companies[i], in: s)
            s.bills.replaceOwed(by: s.companies[i].id, with: ["other": value * 10 + 1_000_000])
            cashBefore = s.cash
            Failure.bankrupt(&s, companyIndex: i, reason: "cash", data: data, context: ctx)
        }
        XCTAssertEqual(e.state.company(id)?.status, .bust)
        XCTAssertEqual(e.state.cash, cashBefore, accuracy: 0.01, "nothing is left for the owner while its bills are unpaid")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testTheOwnerGetsAShareOnlyAfterEveryBillIsPaidInFull() throws {
        var (e, id) = try start()
        var cashBefore = 0.0
        e.update { s, data, ctx in
            let i = s.companyIndex(id)!
            s.bills.replaceOwed(by: s.companies[i].id, with: ["other": 100])
            cashBefore = s.cash
            Failure.bankrupt(&s, companyIndex: i, reason: "cash", data: data, context: ctx)
        }
        XCTAssertEqual(e.state.bills.totalOwed(by: id), 0, accuracy: 0.01, "the bills are cleared")
        XCTAssertGreaterThan(e.state.cash, cashBefore, "what is left reaches the owner")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testALoanStaysOnThePlayerWhenACompanyGoesBankrupt() throws {
        var (e, id) = try start()
        e.update { s, data, ctx in
            let i = s.companyIndex(id)!
            s.bills.replaceOwed(by: s.companies[i].id, with: [:])
            let value = CompanyFigures.assets(s.companies[i], in: s)
            _ = addLoan(&s, balance: value * 10 + 1_000_000)
            Failure.bankrupt(&s, companyIndex: i, reason: "cash", data: data, context: ctx)
        }
        let loan = try XCTUnwrap(e.state.loans.first { $0.id == 9001 })
        XCTAssertGreaterThan(loan.balance, 1_000_000, "the player still owes all of it")
        XCTAssertEqual(e.state.company(id)?.num("clawBk") ?? -1, 0, accuracy: 0.01, "nothing is clawed back: the loan was never the company's")
    }

    private func ownerWealth(_ s: GameState, spent: Double, company id: Int) -> Double {
        let things = s.company(id).map { $0.status.isLive ? max(0, CompanyFigures.assets($0, in: s)) * 0.45 : 0 } ?? 0
        return s.cash + spent - s.loans.reduce(0) { $0 + $1.balance } + things
    }

    func testBorrowDrainAndBankruptcyNeverLeaveTheOwnerRicher() throws {
        var (e, id) = try start()
        var wealth0 = 0.0, spent = 0.0
        e.update { s, data, ctx in
            let i = s.companyIndex(id)!
            s.bills.replaceOwed(by: s.companies[i].id, with: [:])
            wealth0 = ownerWealth(s, spent: 0, company: id)
            let borrowed = max(0, CompanyFigures.assets(s.companies[i], in: s)) * 20 + 50_000_000
            _ = addLoan(&s, balance: borrowed)
            Payments.playerReceives(&s, borrowed, label: "Loan drawn")
            spent = s.cash - 1_000
            Payments.playerPays(&s, spent, label: "Bought a yacht")
            Failure.bankrupt(&s, companyIndex: i, reason: "cash", data: data, context: ctx)
        }
        XCTAssertEqual(e.state.company(id)?.status, .bust)
        XCTAssertNotNil(e.state.loans.first { $0.id == 9001 }, "the loan is the player's and stays")
        XCTAssertLessThanOrEqual(ownerWealth(e.state, spent: spent, company: id), wealth0 + 1, "borrowing and going bankrupt never pays")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testUnpaidBillsFallOnTheCreditorsMinusTheClawBack() throws {
        var (e, id) = try start()
        var cashBefore = 0.0, loss = 0.0
        let handedOver = 2_000_000.0
        e.update { s, data, ctx in
            let i = s.companyIndex(id)!
            s.bills.replaceOwed(by: s.companies[i].id, with: [:])
            s.companies[i].activity.retained = 0
            let things = max(0, CompanyFigures.assets(s.companies[i], in: s)) * 0.45
            let balance = things + handedOver * 5
            s.bills.replaceOwed(by: s.companies[i].id, with: ["other": balance])
            loss = balance - things
            Payments.companyReceives(&s, companyID: id, amount: handedOver, category: "rev", label: "Sales")
            cashBefore = s.cash
            Failure.bankrupt(&s, companyIndex: i, reason: "cash", data: data, context: ctx)
        }
        let clawed = e.state.company(id)?.num("clawBk") ?? 0
        XCTAssertEqual(clawed, handedOver, accuracy: 1, "only what the company handed over is taken back")
        XCTAssertEqual(e.state.cash, cashBefore - handedOver, accuracy: 1, "paid from the account")
        XCTAssertLessThan(clawed, loss, "the creditors still carry the rest of their loss")
        XCTAssertFalse(e.state.loans.contains { $0.name.hasPrefix("Owed to the estate") })
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testClawBackCountsOnlyInsolventMonthsOfTheLastYear() throws {
        let (e, id) = try start()
        var co = try XCTUnwrap(e.state.company(id))
        let now = GameCalendar.monthIndex(week: e.state.week)
        func month(_ m: Int, _ sur: Double, insolvent: Bool) -> ActivityMonth {
            var r = ActivityMonth(monthIndex: m, revenue: 0, profit: 0, retained: 0)
            r.retained = sur; r.insolvent = insolvent
            return r
        }
        co.activityHistory = [month(now - 14, 500, insolvent: true), month(now - 3, 800, insolvent: false), month(now - 1, 1_000, insolvent: true)]
        co.activity.retained = 1_600
        XCTAssertEqual(ClawBack.takenOut(e.state, co), 800, accuracy: 0.01)
    }

    func testASolventCompanyIsWoundUpWithEveryLoanRepaid() throws {
        var (e, id) = try start()
        e.update { s, _, _ in
            s.bills.replaceOwed(by: s.companies[s.companyIndex(id)!].id, with: ["wages": 30_000])
            _ = addLoan(&s, balance: 5_000_000, securedOnAssetsOf: id)
        }
        let cash0 = e.state.cash
        let t = try XCTUnwrap(e.windUpTerms(companyID: id))
        XCTAssertNil(t.refusal)
        XCTAssertGreaterThan(t.debts, 5_030_000 - 1)
        XCTAssertTrue(e.windUpCompany(companyID: id))
        XCTAssertFalse(e.state.loans.contains { $0.id == 9001 }, "repaid at closing")
        XCTAssertFalse(e.state.loans.contains { $0.name == "Test loan" }, "nothing passes to the owner")
        XCTAssertEqual(e.state.cash, cash0 - t.fromAccount + t.toOwner, accuracy: 1)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAnInsolventCompanyCannotBeWoundUpOnlyFiledBankrupt() throws {
        var (e, id) = try start()
        e.update { s, _, _ in
            let things = CompanyFigures.assets(s.companies[s.companyIndex(id)!], in: s)
            _ = addLoan(&s, balance: things * 10 + 1_000_000, securedOnAssetsOf: id)
            Ledger.set(&s, to: 1_000)
        }
        let t = try XCTUnwrap(e.windUpTerms(companyID: id))
        XCTAssertEqual(t.refusal, GameEngine.insolventWindUp)
        XCTAssertTrue(t.refusal?.contains("owes more than it has") ?? false)
        XCTAssertFalse(e.windUpCompany(companyID: id), "a company that owes more than it has cannot be closed")
        XCTAssertEqual(e.state.company(id)?.status, .open)
        XCTAssertTrue(e.state.loans.contains { $0.id == 9001 }, "the loan is untouched")
        XCTAssertTrue(e.fileForBankruptcy(companyID: id))
        XCTAssertEqual(e.state.company(id)?.status, .bust)
        XCTAssertTrue(e.state.inbox.contains { $0.body.contains("You filed for bankruptcy") })
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testASolventCompanyCannotBeFiledBankrupt() throws {
        var (e, id) = try start()
        XCTAssertFalse(e.fileForBankruptcy(companyID: id), "a company that can pay its debts is closed, not filed bankrupt")
        XCTAssertEqual(e.state.company(id)?.status, .open)
    }

    func testNoNewBankLoansForTwoYearsAfterABankruptcy() throws {
        var (e, id) = try start()
        e.update { s, data, ctx in
            Failure.bankrupt(&s, companyIndex: s.companyIndex(id)!, reason: "cash", data: data, context: ctx)
        }
        XCTAssertNotNil(Banking.loanBanUntil(e.state))
        XCTAssertEqual(e.loanOffer(kind: "cons", amount: 10_000).maximum, 0)
        XCTAssertTrue(e.loanAssessment(kind: "cons").refusal?.contains("bankruptcy") ?? false)
        XCTAssertTrue(e.state.inbox.contains { $0.body.contains("No new bank loans for two years") })
        e.update { s, _, _ in s.week += Banking.bankruptcyLoanBanWeeks }
        XCTAssertNil(Banking.loanBanUntil(e.state), "the ban ends after two years")
    }
}
