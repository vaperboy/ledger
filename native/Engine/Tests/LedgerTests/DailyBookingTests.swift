import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class DailyBookingTests: XCTestCase {
    private static let weeks = 8

    private struct Week {
        var booked: [String: Double]
        var sinceLast: [String: Double]
    }

    private struct Run {
        var weeks: [Week] = []
        var idleDays = 0
        var quietDays = 0
        var gaps: [String] = []
        var year: [String: Double] = [:]
        var lastYear: [String: Double] = [:]
        var cash = 0.0
        var tax: [Double] = []
    }

    private func play(_ trade: String, daily: Bool) -> Run? {
        DayAccrual.$isOn.withValue(daily) {
            guard var e = try? GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5) else { return nil }
            e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
            let id = ScenarioTests.start(&e, trade)
            guard id > 0 else { return nil }
            var run = Run()
            var atLast: [String: Double] = e.state.company(id)?.activity.total ?? [:]
            var yesterday = atLast
            for _ in 0..<(Self.weeks * 7) {
                e.nextDay()
                for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
                guard let co = e.state.company(id) else { break }
                let total = co.activity.total
                run.gaps += Ledger.gaps(e.state).map { "\($0.holder) \($0.difference)" }
                if PeriodTotals.expenses(total) == PeriodTotals.expenses(yesterday) { run.quietDays += 1 }
                yesterday = total
                if GameCalendar.slot(ofCompany: id) == e.state.day {
                    var settled = total
                    for (k, v) in DayAccrual.overlay(DayAccrual.store(co)) { settled[k, default: 0] -= v }
                    var since: [String: Double] = [:]
                    for (k, v) in settled { since[k] = v - (atLast[k] ?? 0) }
                    atLast = settled
                    run.weeks.append(Week(booked: co.activity.week, sinceLast: since))
                }
            }
            if let co = e.state.company(id) {
                run.year = co.activity.year
                run.lastYear = co.activity.lastYear
                for (k, v) in DayAccrual.overlay(DayAccrual.store(co)) { run.year[k, default: 0] -= v }
            }
            run.cash = e.state.cash
            run.tax = [e.state.tax.withheld, e.state.tax.paidDividend, e.state.tax.paidGains]
            return run
        }
    }

    func testEveryTradeBooksDailyAndKeepsItsWeeklyTotals() throws {
        let trades = try TradeCatalog.bundled().all.map(\.id)
        var played = 0
        var wrong: [String] = []
        for trade in trades {
            guard let old = play(trade, daily: false), let new = play(trade, daily: true) else { continue }
            played += 1
            XCTAssertTrue(new.gaps.isEmpty, "\(trade): \(new.gaps.prefix(3))")
            XCTAssertEqual(old.weeks.count, new.weeks.count, trade)
            for (n, pair) in zip(old.weeks, new.weeks).enumerated() {
                for key in ["rev"] + PeriodTotals.expenseCategories {
                    let a = pair.0.booked[key] ?? 0, b = pair.1.booked[key] ?? 0
                    if abs(a - b) > 0.01 { wrong.append("\(trade) week \(n) \(key): booked \(a) then \(b)") }
                    let was = pair.0.sinceLast[key] ?? 0, now = pair.1.sinceLast[key] ?? 0
                    if abs(was - now) > 0.01 { wrong.append("\(trade) week \(n) \(key): between runs \(was) then \(now)") }
                }
            }
            for key in ["rev"] + PeriodTotals.expenseCategories where abs((old.year[key] ?? 0) - (new.year[key] ?? 0)) > 0.01 {
                wrong.append("\(trade) year \(key): \(old.year[key] ?? 0) then \(new.year[key] ?? 0)")
            }
            XCTAssertEqual(old.cash, new.cash, accuracy: 0.01, "\(trade) cash")
            XCTAssertEqual(old.tax, new.tax, "\(trade) tax")
            if old.weeks.contains(where: { PeriodTotals.expenses($0.booked) > 0 }) && new.quietDays >= old.quietDays {
                wrong.append("\(trade): quiet days \(old.quietDays) then \(new.quietDays)")
            }
        }
        XCTAssertGreaterThan(played, trades.count / 2)
        XCTAssertTrue(wrong.isEmpty, "\(wrong.count) differences:\n" + wrong.prefix(60).joined(separator: "\n"))
        print("DAILY played \(played) of \(trades.count)")
    }

    func testAnOldSaveCarriesOn() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5)
        e.update { s, _, _ in Ledger.move(&s, 50_000_000, why: "Test funds") }
        let id = ScenarioTests.start(&e, "cafe")
        DayAccrual.$isOn.withValue(false) { ScenarioTests.play(&e, days: 17) }
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var record = s.companies[i].value(CompanyKey.dayAccrual).object
            record["wk"] = nil
            record["w"] = -500
            record["f"] = 900
            s.companies[i].set(CompanyKey.dayAccrual, .object(record))
        }
        let state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        var old = GameEngine(state: state, data: e.data, events: e.events, marketing: e.marketing)
        var changed = 0
        var before = PeriodTotals.expenses(try XCTUnwrap(old.state.company(id)).activity.total)
        for _ in 0..<21 {
            old.nextDay()
            let now = PeriodTotals.expenses(try XCTUnwrap(old.state.company(id)).activity.total)
            if now != before { changed += 1 }
            before = now
            XCTAssertTrue(Ledger.gaps(old.state).isEmpty)
        }
        XCTAssertGreaterThanOrEqual(changed, 14)
    }
}
