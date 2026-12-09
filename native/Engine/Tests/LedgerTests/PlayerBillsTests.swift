import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class PlayerBillsTests: XCTestCase {
    private func twoCafes() throws -> (GameEngine, Int, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 31)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds") }
        guard case .success(let first) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID),
              case .success(let second) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("two cafes") }
        return (e, first, second)
    }

    func testBillsAreKeptOnThePlayerTaggedByBusiness() {
        var bills = PlayerBills()
        bills.add("wages", by: 4, 300)
        bills.add("wages", by: 9, 50)
        bills.add("rent", by: 4, 120)
        XCTAssertEqual(bills.owed("wages", by: 4), 300)
        XCTAssertEqual(bills.owed("wages", by: 9), 50)
        XCTAssertEqual(bills.owed(by: 4), ["wages": 300, "rent": 120])
        XCTAssertEqual(bills.totalOwed(by: 4), 420)
        XCTAssertEqual(bills.totalOwed, 470)
    }

    func testSettlingDropsADustBalance() {
        var bills = PlayerBills()
        bills.add("warr", by: 3, 100)
        bills.settle("warr", by: 3, 99.8, below: 0.5)
        XCTAssertEqual(bills.owed("warr", by: 3), 0)
        XCTAssertTrue(bills.owed.isEmpty)
        bills.add("inv", by: 3, 10)
        bills.settle("inv", by: 3, 25)
        XCTAssertEqual(bills.owed("inv", by: 3), 0)
    }

    func testReceivablesCarryTheirBusinessAndAreReadPerBusiness() {
        var bills = PlayerBills()
        bills.setReceivables([Receivable(amount: 70, dueWeek: 5, willDefault: false, business: 4), Receivable(amount: 30, dueWeek: 6, willDefault: true, business: 4)], of: 4)
        bills.setReceivables([Receivable(amount: 11, dueWeek: 7, willDefault: false, business: 9)], of: 9)
        XCTAssertEqual(bills.receivables(of: 4).count, 2)
        XCTAssertEqual(bills.totalReceivable(of: 4), 100)
        XCTAssertEqual(bills.totalReceivable(of: 9), 11)
        XCTAssertEqual(bills.totalReceivable, 111)
        bills.setReceivables([], of: 4)
        XCTAssertEqual(bills.receivables.map(\.business), [9])
    }

    func testClearingOneBusinessLeavesTheOthers() {
        var bills = PlayerBills()
        bills.add("wages", by: 4, 300)
        bills.add("wages", by: 9, 50)
        bills.setReceivables([Receivable(amount: 70, dueWeek: 5, willDefault: false, business: 4)], of: 4)
        bills.setWageShortfall(20, of: 4)
        bills.setWageShortfall(5, of: 9)
        bills.clear(business: 4)
        XCTAssertEqual(bills.totalOwed(by: 4), 0)
        XCTAssertTrue(bills.receivables(of: 4).isEmpty)
        XCTAssertEqual(bills.wageShortfall(of: 4), 0)
        XCTAssertEqual(bills.owed("wages", by: 9), 50)
        XCTAssertEqual(bills.wageShortfall, 5)
    }

    func testWageShortfallIsOnePlayerFigureWithTheBusinessesAddedUp() {
        var bills = PlayerBills()
        bills.setWageShortfall(20, of: 4)
        bills.setWageShortfall(5, of: 9)
        XCTAssertEqual(bills.wageShortfall, 25)
        bills.setWageShortfall(0, of: 4)
        XCTAssertEqual(bills.wageShortfall, 5)
        XCTAssertEqual(bills.wageShortfall(of: 4), 0)
    }

    func testWeeksNegativeCountsRunningWeeksOnceForThePlayer() {
        var bills = PlayerBills()
        bills.closeWeek(cashBelowZero: true)
        bills.closeWeek(cashBelowZero: true)
        XCTAssertEqual(bills.weeksNegative, 2)
        bills.closeWeek(cashBelowZero: false)
        XCTAssertEqual(bills.weeksNegative, 0)
    }

    func testBillsSurviveASave() throws {
        var bills = PlayerBills()
        bills.add("wages", by: 4, 300.5)
        bills.add("tax", by: 9, 12)
        var receivable = Receivable(amount: 70, dueWeek: 5, willDefault: true, business: 4)
        receivable.set("ic", 88)
        bills.setReceivables([receivable], of: 4)
        bills.setWageShortfall(20, of: 4)
        bills.unpaidMonths = 2
        bills.weeksNegative = 3
        _ = InvoiceBook.issue(&bills, business: 4, week: 2, customer: "Acme", gross: 70, tax: 0, dueWeek: 5, lines: [])
        var state = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 5).state
        state.bills = bills
        let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back.bills, bills)
    }

    func testInvoicesAreNumberedOnceForThePlayerAndReadPerBusiness() {
        var bills = PlayerBills()
        let first = InvoiceBook.issue(&bills, business: 4, week: 1, customer: "Acme", gross: 70, tax: 0, dueWeek: 5, lines: [])
        let second = InvoiceBook.issue(&bills, business: 9, week: 1, customer: "Bolt", gross: 20, tax: 0, dueWeek: 5, lines: [])
        XCTAssertEqual([first, second], ["INV-0001", "INV-0002"])
        XCTAssertEqual(InvoiceBook.records(bills, business: 4).map(\.customer), ["Acme"])
        XCTAssertEqual(InvoiceBook.records(bills, business: 9).map(\.business), [9])
        InvoiceBook.sendDrafts(&bills, business: 4, week: 2)
        XCTAssertEqual(InvoiceBook.records(bills, business: 4).first?.closed, "sent")
        XCTAssertEqual(InvoiceBook.records(bills, business: 9).first?.closed, "draft")
        InvoiceBook.close(&bills, number: first, paid: true, week: 5)
        XCTAssertEqual(InvoiceBook.records(bills, business: 4).first?.closed, "paid")
    }

    func testCompaniesCarryNoBillKeysAndTheBillsLiveOnThePlayer() throws {
        var (e, first, _) = try twoCafes()
        for _ in 0..<(6 * 7) { e.nextDay() }
        for company in e.state.companies {
            for key in ["pay", "recv", "f30", "invb", "wageShort", "unpaid", "negW", "invN"] { XCTAssertNil(company.raw[key], key) }
        }
        XCTAssertFalse(e.state.bills.owed.isEmpty)
        XCTAssertTrue(e.state.bills.owed.keys.allSatisfy { e.state.company($0.business) != nil })
        XCTAssertGreaterThan(e.state.bills.owed.keys.filter { $0.business == first }.count, 0)
    }

    func testBillsComeDueAndGetPaidFromTheOneAccount() throws {
        var (e, first, second) = try twoCafes()
        e.update { s, _, ctx in
            s.bills.replaceOwed(by: first, with: ["other": 40_000, "rent": 10_000])
            s.bills.replaceOwed(by: second, with: ["other": 15_000])
            Ledger.set(&s, to: 5_000_000)
            let t = Payday.dayNumber(week: s.week, day: s.day)
            let cash0 = s.cash
            let paid = Payday.payBills(&s, s.companyIndex(first)!, today: t, context: ctx).paid
            XCTAssertEqual(paid, 50_000, accuracy: 1)
            XCTAssertEqual(s.cash, cash0 - 50_000, accuracy: 1)
            XCTAssertEqual(s.bills.totalOwed(by: first), 0, accuracy: 0.5)
            XCTAssertEqual(s.bills.owed("other", by: second), 15_000, "another business's bills wait for their own bill day")
        }
    }

    func testShortWagesOfTwoBusinessesAreTaggedAndAddedUpOnThePlayer() throws {
        var (e, first, second) = try twoCafes()
        e.update { s, data, ctx in
            s.bills.replaceOwed(by: first, with: ["wages": 8_000_000_000])
            s.bills.replaceOwed(by: second, with: ["wages": 6_000_000_000])
            Ledger.set(&s, to: 1_000_000)
            let t = Payday.dayNumber(week: s.week, day: s.day)
            Payday.runPayroll(&s, s.companyIndex(first)!, today: t, data: data, context: ctx)
            Payday.runPayroll(&s, s.companyIndex(second)!, today: t, data: data, context: ctx)
            XCTAssertGreaterThan(s.bills.wageShortfall(of: first), 0)
            XCTAssertGreaterThan(s.bills.wageShortfall(of: second), 0)
            XCTAssertEqual(s.bills.wageShortfall, s.bills.wageShortfall(of: first) + s.bills.wageShortfall(of: second), accuracy: 1e-6)
            XCTAssertEqual(s.bills.owed("wages", by: first), s.bills.wageShortfall(of: first), accuracy: 1)
        }
    }

    func testMissedTaxMonthsCountOnceForThePlayerWhateverTheNumberOfBusinesses() throws {
        var (e, first, second) = try twoCafes()
        e.update { s, data, ctx in
            s.overdraftLimit = 0
            for id in [first, second] {
                let i = s.companyIndex(id)!
                s.companies[i].status = .open
                s.bills.set("tax", by: id, 90_000_000)
            }
            Ledger.set(&s, to: 0)
            MonthEnd.closeMonth(&s, data: data, context: ctx)
            XCTAssertEqual(s.bills.unpaidMonths, 1)
            MonthEnd.closeMonth(&s, data: data, context: ctx)
            XCTAssertEqual(s.bills.unpaidMonths, 2)
            for id in [first, second] { s.bills.set("tax", by: id, 0) }
            MonthEnd.closeMonth(&s, data: data, context: ctx)
            XCTAssertEqual(s.bills.unpaidMonths, 0)
        }
    }

    func testBillsOfABankruptBusinessAreGoneButTheOthersStay() throws {
        var (e, first, second) = try twoCafes()
        e.update { s, data, ctx in
            s.bills.replaceOwed(by: first, with: ["other": 1_000])
            s.bills.replaceOwed(by: second, with: ["other": 2_000])
            Failure.bankrupt(&s, companyIndex: s.companyIndex(first)!, reason: "cash", data: data, context: ctx)
            XCTAssertEqual(s.bills.totalOwed(by: first), 0)
            XCTAssertEqual(s.bills.owed("other", by: second), 2_000)
        }
    }

    func testAnOldCompanyRecordWithBillKeysIsNotConverted() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 5)
        var raw = try XCTUnwrap(JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(e.state)).object)
        raw["cos"] = .array([.object(["id": 3, "type": "cafe", "pay": .object(["wages": 500]), "recv": .array([.object(["a": 90, "due": 4, "bad": false])])])])
        let loaded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(JSONValue.object(raw)))
        XCTAssertTrue(loaded.bills.owed.isEmpty)
        XCTAssertTrue(loaded.bills.receivables.isEmpty)
    }
}
