import XCTest
import GameCore
@testable import Businesses
@testable import Simulation

final class DayAccrualTests: XCTestCase {
    private struct Day {
        var profit: Double
        var books: Double
        var unbooked: Double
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
            out.append(Day(profit: e.dayResult?.profit ?? 0, books: PeriodTotals.profit(co.activity.total), unbooked: DayAccrual.unbooked(co),
                           expenses: PeriodTotals.expenses(co.activity.total), monthEnd: GameCalendar.isMonthEnd(week: e.state.week, day: e.state.day)))
        }
        return out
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
            let accrued: Double = days[b].unbooked - days[a].unbooked
            XCTAssertEqual(shown, booked + accrued, accuracy: Double(b - a), "\(trade): day results \(shown) vs month books \(booked) + accrual \(accrued)")
            let monthCosts: Double = days[b].expenses - days[a].expenses
            XCTAssertLessThan(abs(accrued), monthCosts * 0.35, "\(trade): accrual left open at month end is under a week of costs")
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

    func testEachCompanyKeepsTodayAndYesterdaysResult() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5, story: .fresh, tradeID: "cafe", companyName: "C", tutorial: false)
        let id = try XCTUnwrap(e.state.companies.first?.id)
        var before = 0.0
        for _ in 0..<10 {
            e.nextDay()
            let co = try XCTUnwrap(e.state.company(id))
            XCTAssertEqual(DayAccrual.profitToday(co), e.dayResult?.profit ?? 0, accuracy: 0.5)
            XCTAssertEqual(DayAccrual.profitYesterday(co), before, accuracy: 0.5)
            before = DayAccrual.profitToday(co)
        }
    }
}
