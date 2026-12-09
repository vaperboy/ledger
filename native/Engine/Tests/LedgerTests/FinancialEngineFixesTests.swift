import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class FinancialEngineFixesTests: XCTestCase {
    private func cafe(seed: Int = 7) throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else {
            XCTFail("cafe could not be started"); throw SetupFailure("no cafe")
        }
        return (e, id)
    }

    func testSellingEquipmentBelowBookValueBooksTheLoss() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            s.setEquipmentRecords(.object(["oven": .object(["n": .number(1), "bv": .number(10_000), "cost": .number(20_000)])]), for: s.companies[i].id)
            var b = s.companies[i].activity; b.year = [:]; b.month = [:]; s.companies[i].activity = b
        }
        let cash0 = e.state.cash
        var got = 0.0
        e.update { s, _, _ in got = EquipmentMarket.sellAll(&s, companyID: id, equipmentID: "oven") }
        XCTAssertEqual(got, 7_000, accuracy: 1)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(e.state.cash - cash0, 7_000, accuracy: 1)
        XCTAssertEqual(co.activity.year["loss"] ?? 0, 3_000, accuracy: 1, "book value 10000 sold for 7000")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testLongUnpaidBillsAreDetected() throws {
        let (e, id) = try cafe(seed: 9)
        let co = try XCTUnwrap(e.state.company(id))
        let t = Payday.dayNumber(week: e.state.week, day: e.state.day)
        var cfg = Payday.config(co, today: t)
        cfg.billShortMonths = 3
        var c1 = co; c1.set("pr29", cfg.json)
        XCTAssertFalse(Payday.unpaidForMonths(c1, bills: e.state.bills, today: t), "three months short is not yet enough")
        cfg.billShortMonths = 4
        var c2 = co; c2.set("pr29", cfg.json)
        XCTAssertTrue(Payday.unpaidForMonths(c2, bills: e.state.bills, today: t))
        var overdueBills = e.state.bills; overdueBills.unpaidMonths = 6
        XCTAssertTrue(Payday.unpaidForMonths(co, bills: overdueBills, today: t))
    }

    func testProfitableButOutOfCash() throws {
        var (e, id) = try cafe(seed: 5)
        var room = 0.0
        e.update { s, _, ctx in
            let i = s.companyIndex(id)!
            Ledger.moveRaw(&s, -s.cash, businessID: id)
            var b = s.companies[i].activity
            b.month = [:]; b.year = [:]
            b.add("rev", 10_000_000); b.add("cogs", 2_000_000); b.add("wages", 1_000_000)
            s.companies[i].activity = b
            s.bills.setReceivables([Receivable(amount: 9_000_000, dueWeek: s.week + 6, willDefault: false, business: id)], of: id)
            s.bills.replaceOwed(by: s.companies[i].id, with: ["wages": 1e12, "other": 1e12, "rent": 1e12])
            room = ctx.overdraftRoom(s.companies[i], s)
        }
        let before = try XCTUnwrap(e.state.company(id))
        XCTAssertGreaterThan(PeriodTotals.profit(before.activity.month), 0, "profitable on paper")
        XCTAssertGreaterThan(e.state.bills.totalReceivable(of: id), 0)
        XCTAssertEqual(e.state.cash, 0, accuracy: 1)

        e.update { s, data, ctx in
            let i = s.companyIndex(id)!
            let t = Payday.dayNumber(week: s.week, day: s.day)
            let r = Payday.runPayroll(&s, i, today: t, data: data, context: ctx)
            XCTAssertGreaterThan(r.short, 0, "payroll could not be paid in full")
            _ = Payday.payBills(&s, i, today: t, context: ctx)
        }
        let after = try XCTUnwrap(e.state.company(id))
        let t = Payday.dayNumber(week: e.state.week, day: e.state.day)
        XCTAssertGreaterThanOrEqual(e.state.cash, -room - 1, "never beyond the overdraft room")
        XCTAssertLessThan(e.state.cash, 0, "the account is overdrawn although the month was profitable")
        XCTAssertNotNil(Payday.config(after, today: t).lateSince, "wages are late")
        XCTAssertGreaterThan(e.state.bills.wageShortfall(of: id), 0)
        XCTAssertGreaterThan(e.state.bills.owed("wages", by: id), 0, "wages are still owed")
        XCTAssertEqual(e.state.bills.receivables(of: id).count, 1, "the cash is still with the customers")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }
}
