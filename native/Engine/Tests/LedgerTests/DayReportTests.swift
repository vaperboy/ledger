import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class DayReportTests: XCTestCase {
    private func cafeEngine() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 50_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: "cafe", cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        return (e, id)
    }

    func testEachDayReportsTheBooksAndSalesOfThatDay() throws {
        var (e, id) = try cafeEngine()
        XCTAssertNotEqual(id, 0)
        var sold = 0
        var booked = false
        for _ in 0..<21 {
            let before = e
            let out = e.nextDay()
            guard !out.gameOver else { break }
            let r = e.dayReport(from: before, fresh: out.newMessages)
            XCTAssertEqual(r.week, e.state.week)
            XCTAssertEqual(r.day, e.state.day)
            guard let co = r.companies.first(where: { $0.id == id }) else { return XCTFail("the company is in the day report") }
            let then = before.state.companies.first { $0.id == id }!.activity.total
            let after = e.state.companies.first { $0.id == id }!
            let now = after.activity.total
            let log = DailyTrade.soldOn(after, week: e.state.week, day: e.state.day)
            XCTAssertEqual(co.booked.revenue, (now["rev"] ?? 0) - (then["rev"] ?? 0), accuracy: 0.01)
            XCTAssertEqual(co.booked.profitBeforeTax, PeriodTotals.profit(now) - PeriodTotals.profit(then), accuracy: 0.01)
            XCTAssertEqual(co.units, Int(log["u"].double.rounded()))
            XCTAssertEqual(co.sales, log["r"].double, accuracy: 0.01)
            XCTAssertEqual(co.profit, DayAccrual.profitToday(after), accuracy: 0.01)
            XCTAssertEqual(co.costs, max(0, co.sales - co.profit), accuracy: 0.01)
            XCTAssertEqual(r.units, r.companies.reduce(0) { $0 + $1.units })
            XCTAssertEqual(r.sales, r.companies.reduce(0) { $0 + $1.sales }, accuracy: 0.01)
            XCTAssertEqual(r.profit, e.dayResult?.profit ?? r.profit, accuracy: 1)
            XCTAssertGreaterThanOrEqual(r.moneyIn, 0)
            XCTAssertGreaterThanOrEqual(r.moneyOut, 0)
            XCTAssertTrue(r.costLines.allSatisfy { $0.amount > 0 })
            booked = booked || !r.booked.isEmpty
            sold += r.units
        }
        XCTAssertGreaterThan(sold, 0)
        XCTAssertTrue(booked)
    }

    func testTheDayCarriesItsNewsAndWhatWaitsForThePlayer() throws {
        var (e, _) = try cafeEngine()
        let before = e
        let out = e.nextDay()
        e.update { s, _, _ in
            s.note("A big order", tone: "good")
            s.note("A fine arrived", tone: "bad")
            s.note("Just so you know")
        }
        let ask = Message(raw: ["title": .string("Approve the budget"), "tone": .string("n"), "status": .string("open"), "opts": .array([.option("Ok")])])
        let letter = Message(raw: ["title": .string("A letter"), "tone": .string("n"), "kind": .string("doc"), "status": .string("done")])
        let r = e.dayReport(from: before, fresh: out.newMessages + [ask, letter])
        XCTAssertTrue(r.good.contains("A big order"))
        XCTAssertTrue(r.bad.contains("A fine arrived"))
        XCTAssertTrue(r.notes.contains("Just so you know"))
        XCTAssertTrue(r.messages.contains("A letter"))
        XCTAssertFalse(r.messages.contains("Approve the budget"))
        XCTAssertEqual(r.waiting, e.openDecisions.map(\.title).filter { !$0.isEmpty })
    }
}
