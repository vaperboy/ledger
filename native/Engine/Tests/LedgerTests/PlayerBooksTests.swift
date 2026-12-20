import Countries
import XCTest
import GameCore
import Finance
import Businesses
import Simulation

final class PlayerBooksTests: XCTestCase {
    private func gameWithCafe() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 5_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID, quickSetup: false) else { throw SetupFailure("could not start a company") }
        return (e, id)
    }

    func testPlayerBooksRollWeekMonthYear() {
        var b = PlayerBooks()
        b.add("rev", 100)
        b.add("cogs", 30)
        XCTAssertEqual(b.sales(.week), 100)
        XCTAssertEqual(b.profit(.week), 70)
        b.startWeek()
        XCTAssertEqual(b.sales(.week), 0)
        XCTAssertEqual(b.sales(.month), 100)
        b.startMonth()
        XCTAssertEqual(b.sales(.month), 0)
        XCTAssertEqual(b.sales(.year), 100)
        b.startYear()
        XCTAssertEqual(b.sales(.year), 0)
        XCTAssertEqual(b.sales(.lastYear), 100)
        XCTAssertEqual(b.sales(.allTime), 100)
    }

    func testActivityFiguresAreFiguresPerPeriodWithUnitsAndCustomers() {
        var a = ActivityFigures()
        a.add("rev", 250)
        a.add("wages", 50)
        a.addUnits(10)
        a.addCustomers(4)
        XCTAssertEqual(a.sales(.week), 250)
        XCTAssertEqual(a.estimatedProfit(.month), 200)
        XCTAssertEqual(a.units.week, 10)
        XCTAssertEqual(a.customers.week, 4)
        a.startWeek()
        XCTAssertEqual(a.sales(.week), 0)
        XCTAssertEqual(a.units.week, 0)
        XCTAssertEqual(a.sales(.month), 250)
        XCTAssertEqual(a.units.month, 10)
    }

    func testActivityMonthHistoryKeepsSixtyMonths() {
        var a = ActivityFigures()
        for m in 0..<70 { a.add("rev", 1); a.closeMonth(monthIndex: m); a.startMonth() }
        XCTAssertEqual(a.history.count, ActivityFigures.historyMonths)
        XCTAssertEqual(a.history.last?.monthIndex, 69)
        XCTAssertEqual(a.history.last?.revenue, 1)
    }

    func testPlayerBooksSurviveSaveAndLoad() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
        e.update { s, _, _ in s.books.add("rev", 123); s.books.closeMonth(monthIndex: 3, cash: 456) }
        let loaded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertEqual(loaded.books.sales(.week), 123)
        XCTAssertEqual(loaded.books.cash(atMonth: 3), 456)
    }

    func testCompanyReceivesAndPaysMoveOnlyPlayerCashAndBookToPlayerAndBusiness() throws {
        var (e, id) = try gameWithCafe()
        let before = e.state.cash
        e.update { s, _, _ in
            Payments.companyReceives(&s, companyID: id, amount: 1_000, category: "rev", label: "Test sale")
            _ = Payments.companyPays(&s, companyID: id, amount: 400, category: "cogs", label: "Test stock")
        }
        XCTAssertEqual(e.state.cash, before + 600, accuracy: 0.01)
        XCTAssertEqual(e.state.books.sales(.week), 1_000, accuracy: 0.01)
        XCTAssertEqual(e.state.books.week["cogs"] ?? 0, 400, accuracy: 0.01)
        let activity = try XCTUnwrap(e.state.company(id)).activity
        XCTAssertEqual(activity.sales(.week), 1_000, accuracy: 0.01)
        XCTAssertEqual(activity.estimatedProfit(.week), 600, accuracy: 0.01)
        XCTAssertEqual(AccountingLedger.rows(e.state, businessID: id).reduce(0) { $0 + $1.amount }, 600, accuracy: 0.01)
    }

    func testUntaggedMoneyDoesNotTouchBusinessFigures() throws {
        var (e, id) = try gameWithCafe()
        e.update { s, _, _ in s.books.add("rev", 0); Ledger.move(&s, 500, why: "Gift") }
        XCTAssertEqual(try XCTUnwrap(e.state.company(id)).activity.sales(.week), 0)
        XCTAssertTrue(AccountingLedger.rows(e.state, businessID: id).isEmpty)
    }

    func testPlayerWeekRollsWhenTheWeekTurns() throws {
        var (e, _) = try gameWithCafe()
        e.update { s, _, _ in s.books.add("rev", 777) }
        let start = e.state.week
        while e.state.week == start { e.nextDay() }
        XCTAssertEqual(e.state.books.week["rev"] ?? 0, 0, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(e.state.books.sales(.month), 0)
        XCTAssertGreaterThanOrEqual(e.state.books.sales(.allTime), 777)
    }

    func testPlayerHistoryGainsOneRecordAtMonthEnd() throws {
        var (e, _) = try gameWithCafe()
        let count = e.state.books.history.count
        let month = GameCalendar.monthIndex(week: e.state.week)
        while GameCalendar.monthIndex(week: e.state.week) == month { e.nextDay() }
        XCTAssertEqual(e.state.books.history.count, count + 1)
        XCTAssertEqual(e.state.books.history.last?.monthIndex, month)
        XCTAssertNotNil(e.state.books.cash(atMonth: month))
    }

    func testPlayerLedgerKeepsOnlyTheLastHundredAndFourWeeks() throws {
        var (e, id) = try gameWithCafe()
        e.update { s, _, _ in
            for w in 0..<(AccountingLedger.keepWeeks + 30) {
                s.week = w
                Payments.companyReceives(&s, companyID: id, amount: 10, category: "rev", label: "Weekly")
            }
        }
        let weeks = Set(AccountingLedger.rows(e.state, businessID: id).map(\.week))
        XCTAssertLessThanOrEqual(weeks.count, AccountingLedger.keepWeeks)
        XCTAssertEqual(weeks.max(), AccountingLedger.keepWeeks + 29)
    }
}
