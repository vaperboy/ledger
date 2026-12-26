import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class DayAccrualTests: XCTestCase {
    private struct Day {
        var profit: Double
        var books: Double
        var open: Double
        var expenses: Double
        var monthEnd: Bool
    }

    private func play(_ trade: String, country: String, days: Int) throws -> [Day] {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 5, story: .fresh, tradeID: trade, companyName: "C", tutorial: false)
        let id = try XCTUnwrap(e.state.companies.first?.id)
        var out: [Day] = []
        for _ in 0..<days {
            e.nextDay()
            let co = try XCTUnwrap(e.state.company(id))
            out.append(Day(profit: e.dayResult?.profit ?? 0, books: PeriodTotals.profit(co.activity.total),
                           open: DayAccrual.overlayProfit(DayAccrual.store(co)),
                           expenses: PeriodTotals.expenses(co.activity.total), monthEnd: GameCalendar.isMonthEnd(week: e.state.week, day: e.state.day)))
        }
        return out
    }

    private func midWeek() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5, story: .fresh, tradeID: "bakery", companyName: "C", tutorial: false)
        let id = try XCTUnwrap(e.state.companies.first?.id)
        e.update { s, _, _ in Ledger.move(&s, 10_000_000, why: "Test funds") }
        for _ in 0..<80 where e.state.company(id).map({ $0.status == .open && abs(PeriodTotals.profit(DayAccrual.store($0).accrued)) >= 1 }) != true { e.nextDay() }
        return (e, id)
    }

    private func checkSettledWhenGone(_ leave: (inout GameEngine, Int) -> Void, paid: (Double) -> Double = { $0 }, file: StaticString = #filePath, line: UInt = #line) throws {
        let (e, id) = try midWeek()
        let co = try XCTUnwrap(e.state.company(id), file: file, line: line)
        let open = PeriodTotals.profit(DayAccrual.store(co).accrued)
        XCTAssertGreaterThanOrEqual(abs(open), 1, file: file, line: line)
        var owed = e, settledAlready = e
        settledAlready.update { s, _, _ in
            var st = DayAccrual.store(s.companies[s.companyIndex(id)!])
            st.accrued = [:]
            s.companies[s.companyIndex(id)!].set(DayAccrual.key, st.json)
        }
        leave(&owed, id)
        leave(&settledAlready, id)
        XCTAssertEqual(owed.state.company(id)?.status, .sold, file: file, line: line)
        XCTAssertEqual(owed.state.cash - settledAlready.state.cash, paid(open.rounded()), accuracy: 1, file: file, line: line)
        XCTAssertTrue(DayAccrual.store(try XCTUnwrap(owed.state.company(id))).accrued.isEmpty, file: file, line: line)
        XCTAssertTrue(Ledger.gaps(owed.state).isEmpty, "\(Ledger.gaps(owed.state))", file: file, line: line)
        let books = owed.state.books.total
        let cash = owed.state.cash
        owed.update { s, _, _ in DayAccrual.lift(&s) }
        owed.update { s, _, _ in DayAccrual.apply(&s) }
        XCTAssertEqual(owed.state.books.total, books, file: file, line: line)
        XCTAssertEqual(owed.state.cash, cash, accuracy: 0.001, file: file, line: line)
    }

    func testClosingACompanyDownBetweenTwoDaysSettlesWhatTheDaysBooked() throws {
        try checkSettledWhenGone({ e, id in
            XCTAssertTrue(e.windUpCompany(companyID: id, now: 0))
            e.settleClosingAuctions(now: 3 * 86_400)
        }, paid: { min(0, $0) })
    }

    func testACompanySoldBetweenTwoDaysSettlesWhatTheDaysBooked() throws {
        try checkSettledWhenGone { e, id in
            e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .sold } }
        }
    }

    func testThirtyDayResultsAddUpToTheMonthsBooks() throws {
        for (trade, country) in [("cafe", "UK"), ("bakery", "NO"), ("barber", "DE")] {
            let days = try play(trade, country: country, days: 75)
            let ends: [Int] = days.indices.filter { days[$0].monthEnd }
            XCTAssertGreaterThanOrEqual(ends.count, 2, trade)
            guard ends.count >= 2 else { continue }
            let a = ends[0], b = ends[1]
            let shown: Double = days[(a + 1)...b].reduce(0) { $0 + $1.profit }
            let booked: Double = days[b].books - days[a].books
            XCTAssertEqual(shown, booked, accuracy: Double(b - a), "\(trade): day results \(shown) vs month books \(booked)")
            let monthCosts: Double = days[b].expenses - days[a].expenses
            XCTAssertLessThan(abs(days[b].open - days[a].open), monthCosts * 0.35, "\(trade): accrual left open at month end is under a week of costs")
            let worstDay: Double = days[(a + 1)...b].map { $0.profit }.min() ?? 0
            XCTAssertGreaterThan(worstDay, -monthCosts * 0.5, "\(trade): no single day carries the month's bills")
            let losingDays: Int = days[(a + 1)...b].filter { $0.profit < 0 }.count
            if booked < 0 { XCTAssertGreaterThanOrEqual(losingDays * 3, b - a, "\(trade): a losing month shows losing days") }
        }
    }

    func testEachCompanyKeepsItsLastDaysProfit() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5, story: .fresh, tradeID: "bakery", companyName: "C", tutorial: false)
        let id = try XCTUnwrap(e.state.companies.first?.id)
        var shown: [Double] = []
        for _ in 0..<12 {
            e.nextDay()
            shown.append(e.dayResult?.profit ?? 0)
        }
        let kept: [Double] = e.companyDayProfits(companyID: id)
        XCTAssertEqual(kept.count, DayAccrual.daysKept)
        for (a, b) in zip(kept, shown.suffix(DayAccrual.daysKept)) { XCTAssertEqual(a, b, accuracy: 1) }
    }

    func testEachCompanyKeepsTodaysResult() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5, story: .fresh, tradeID: "cafe", companyName: "C", tutorial: false)
        let id = try XCTUnwrap(e.state.companies.first?.id)
        for _ in 0..<10 {
            e.nextDay()
            let co = try XCTUnwrap(e.state.company(id))
            XCTAssertEqual(DayAccrual.profitToday(co), e.dayResult?.profit ?? 0, accuracy: 0.5)
        }
    }
}
