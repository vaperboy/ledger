import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class OneAccountLimitedCompanyTests: XCTestCase {
    private func start(seed: Int = 17) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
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
            let ref = AssetRef(kind: .equipment, id: 9002)
            try? s.holdings.add(HoldingRecord(ref: ref, owner: s.playerOwner, usedBy: businessID, detail: ["mbv": .number(balance)]))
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
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 11)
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

    func testASolventCompanyIsWoundUpWithEveryLoanRepaid() throws {
        var (e, id) = try start()
        e.update { s, _, _ in
            s.bills.replaceOwed(by: s.companies[s.companyIndex(id)!].id, with: ["wages": 30_000])
            _ = addLoan(&s, balance: 5_000_000, securedOnAssetsOf: id)
        }
        let cash0 = e.state.cash
        let t = try XCTUnwrap(e.windUpTerms(companyID: id))
        XCTAssertGreaterThan(t.debts, 5_030_000 - 1)
        XCTAssertTrue(e.windUpCompany(companyID: id, now: 0))
        e.settleClosingAuctions(now: 3 * 86_400)
        XCTAssertFalse(e.state.loans.contains { $0.id == 9001 }, "repaid at closing")
        XCTAssertFalse(e.state.loans.contains { $0.name == "Test loan" }, "nothing passes to the owner")
        XCTAssertEqual(e.state.cash, cash0 - t.fromAccount + t.toOwner, accuracy: 1)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }
}
