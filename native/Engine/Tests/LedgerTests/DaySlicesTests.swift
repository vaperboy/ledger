import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class DaySlicesTests: XCTestCase {
    private func engine(cafes count: Int, seed: Int = 4242) throws -> (GameEngine, [Int]) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        var ids: [Int] = []
        e.update { s, data, ctx in
            Ledger.move(&s, 400_000_000, why: "Test funds")
            for _ in 0..<count {
                guard case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) else { continue }
                let est = CompanySetup.estimate(tradeID: "cafe", cityID: s.player.cityID, size: 1, state: s, data: data)
                Payments.injectCash(&s, companyID: i, amount: (est?.total ?? 1_000_000) * 1.6 + 3_000_000)
                _ = CompanySetup.quickSetup(&s, companyID: i, data: data)
                ids.append(i)
            }
        }
        return (e, ids)
    }

    private func lastRun(_ e: GameEngine, _ id: Int) -> Int { e.state.company(id)?.value("slotRun").int ?? -1 }

    func testSlotsSpreadConsecutiveCompaniesOverAllSevenWeekdays() {
        XCTAssertEqual(Set((0..<7).map { GameCalendar.slot(ofCompany: 1000 + $0) }).count, 7)
        XCTAssertEqual(GameCalendar.slot(ofCompany: 1007), GameCalendar.slot(ofCompany: 1000))
    }

    func testACycleStartsOnTheSlotDayAndEqualsTheWeekFromThenOn() {
        let id = 1003
        let slot = GameCalendar.slot(ofCompany: id)
        for week in 3...5 {
            for day in 0..<7 {
                XCTAssertEqual(GameCalendar.cycle(companyID: id, week: week, day: day), day < slot ? week - 1 : week)
            }
        }
    }

    func testEachMonthEndWeekHasExactlyOneLastDayOfTheMonth() {
        for week in 0..<400 {
            let days = (0..<7).filter { GameCalendar.isMonthEnd(week: week, day: $0) }
            XCTAssertEqual(days.count, GameCalendar.isMonthEnd(week: week) ? 1 : 0, "week \(week)")
            let years = (0..<7).filter { GameCalendar.isYearEnd(week: week, day: $0) }
            XCTAssertEqual(years.count, GameCalendar.isYearEnd(week: week) ? 1 : 0, "week \(week)")
        }
    }

    func testCompaniesRunTheirModelOnTheirOwnWeekday() throws {
        var (e, ids) = try engine(cafes: 4)
        XCTAssertEqual(ids.count, 4)
        var runDays = Set<Int>()
        var previous: [Int: Int] = [:]
        for _ in 0..<(4 * 7) {
            e.nextDay()
            for id in ids {
                let now = lastRun(e, id)
                if let before = previous[id], now != before {
                    XCTAssertEqual(e.state.day, GameCalendar.slot(ofCompany: id), "company \(id) ran on day \(e.state.day)")
                    XCTAssertEqual(now, e.state.week * 7 + e.state.day)
                    runDays.insert(e.state.day)
                }
                previous[id] = now
            }
        }
        XCTAssertEqual(runDays, Set(ids.map { GameCalendar.slot(ofCompany: $0) }), "every company ran, each on its own day")
        XCTAssertGreaterThan(runDays.count, 1, "the companies do not all act on the same day")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testExactlyOneModelRunInAnySevenDays() throws {
        var (e, ids) = try engine(cafes: 1)
        let id = try XCTUnwrap(ids.first)
        for _ in 0..<(3 * 7) { e.nextDay() }
        var runs: [Int] = []
        var before = lastRun(e, id)
        for _ in 0..<(8 * 7) {
            e.nextDay()
            let now = lastRun(e, id)
            runs.append(now != before ? 1 : 0)
            before = now
        }
        for start in 0...(runs.count - 7) { XCTAssertEqual(runs[start..<(start + 7)].reduce(0, +), 1, "window from day \(start)") }
    }

    func testNothingWaitsForTheWeekToClose() throws {
        var (e, ids) = try engine(cafes: 7)
        let slots = Set(ids.map { GameCalendar.slot(ofCompany: $0) })
        var ranOn = Set<Int>()
        var previous: [Int: Int] = [:]
        for _ in 0..<(5 * 7) {
            let out = e.nextDay()
            for id in ids {
                let now = lastRun(e, id)
                if let before = previous[id], now != before { ranOn.insert(e.state.day); if out.completedWeek { XCTAssertEqual(GameCalendar.slot(ofCompany: id), 0) } }
                previous[id] = now
            }
        }
        XCTAssertEqual(ranOn, slots)
        XCTAssertGreaterThanOrEqual(slots.count, 3)
    }

    func testAStepsMoneyLandsOnTheDayItRuns() throws {
        var (e, ids) = try engine(cafes: 1)
        let id = try XCTUnwrap(ids.first)
        for _ in 0..<(4 * 7) { e.nextDay() }
        var ran = 0
        let start = lastRun(e, id)
        for _ in 0..<(2 * 7) {
            let cash = e.state.cash, flow = e.state.cashFlow.values.reduce(0, +)
            e.nextDay()
            XCTAssertNil(e.state.rest[StateKey.heldMoney])
            XCTAssertEqual(e.state.cash - cash, e.state.cashFlow.values.reduce(0, +) - flow, accuracy: 0.01, "week \(e.state.week) day \(e.state.day)")
            if lastRun(e, id) != start { ran += 1 }
        }
        XCTAssertGreaterThan(ran, 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAWeekAlreadyWorkedOutIsNotWorkedOutAgain() throws {
        var (e, ids) = try engine(cafes: 3)
        for _ in 0..<(3 * 7) { e.nextDay() }
        let runs = ids.map { lastRun(e, $0) }
        e.update { s, _, _ in s.rest[StateKey.weekWorkedOutUntil] = .number(Double(s.week + 1)) }
        while e.state.day < 6 { e.nextDay() }
        XCTAssertEqual(ids.map { lastRun(e, $0) }, runs)
        for _ in 0..<7 { e.nextDay() }
        XCTAssertTrue(zip(ids.map { lastRun(e, $0) }, runs).allSatisfy { $0 != $1 })
    }

    func testAMonthClosesOnItsRealLastDay() throws {
        var (e, ids) = try engine(cafes: 1)
        let id = try XCTUnwrap(ids.first)
        var count = e.state.company(id)?.activityHistory.count ?? 0
        var closes = 0
        for _ in 0..<(14 * 7) {
            e.nextDay()
            let n = e.state.company(id)?.activityHistory.count ?? 0
            if n != count {
                closes += 1
                XCTAssertTrue(GameCalendar.isMonthEnd(week: e.state.week, day: e.state.day), "closed on week \(e.state.week) day \(e.state.day)")
                count = n
            }
        }
        XCTAssertGreaterThanOrEqual(closes, 2)
    }
}
