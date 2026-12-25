import XCTest
import GameCore
import Finance
@testable import Businesses
import SaveSystem
@testable import Simulation

final class LastSevenDaysTests: XCTestCase {
    private static let days = 60

    private struct Totals {
        var profit: Double
        var sales: Double
    }

    private func soFar(_ e: GameEngine, _ co: Company) -> Totals {
        Totals(profit: PeriodTotals.profit(co.activity.total) + DayAccrual.unbooked(co), sales: (co.activity.total["rev"] ?? 0) + e.unbookedTakings(co))
    }

    private func cards(_ e: GameEngine) -> BusinessResultFigures {
        e.state.liveCompanies.reduce(into: BusinessResultFigures(sales: 0, estimatedProfit: 0)) { (sum: inout BusinessResultFigures, co: Company) in
            guard let r = e.businessResults(companyID: co.id) else { return }
            sum.sales += r.lastSevenDays.sales
            sum.estimatedProfit += r.lastSevenDays.estimatedProfit
        }
    }

    private func rich(_ country: String, seed: Int) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        return e
    }

    private func answer(_ e: inout GameEngine) {
        for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
    }

    func testCardsAddUpToHomeEveryDayWhenBusinessesOpenMidWeek() throws {
        let opening: [Int: String] = [2: "cafe", 10: "barber", 18: "bakery", 25: "cleaning"]
        var e = try rich("UK", seed: 11)
        var ids: [Int] = []
        var ends: [Int: [Totals]] = [:]
        var oldRuleOff = 0
        var checkedWindows = 0
        for day in 1...Self.days {
            if let trade = opening[day] {
                let id = ScenarioTests.start(&e, trade)
                XCTAssertGreaterThan(id, 0, trade)
                ids.append(id)
                ends[id] = [Totals(profit: 0, sales: 0)]
            }
            answer(&e)
            if day % 9 == 0, let id = ids.first {
                e.update { s, _, _ in Payments.companyPays(&s, companyID: id, amount: 750, category: "oth", label: "Paid between two days") }
            }
            for id in ids { ends[id]?.append(soFar(e, try XCTUnwrap(e.state.company(id)))) }
            _ = e.nextDay()

            let home = e.playerLastSevenDays
            let sum = cards(e)
            XCTAssertEqual(sum.estimatedProfit, home.estimatedProfit, accuracy: 0.001, "day \(day)")
            XCTAssertEqual(sum.sales, home.sales, accuracy: 0.001, "day \(day)")

            for id in ids {
                let co = try XCTUnwrap(e.state.company(id))
                let kept = try XCTUnwrap(ends[id])
                let before = kept.suffix(DayAccrual.windowDays).first ?? Totals(profit: 0, sales: 0)
                let now = soFar(e, co)
                let shown = e.lastSevenDays(co)
                XCTAssertEqual(shown.estimatedProfit, now.profit - before.profit, accuracy: 0.01, "\(co.type) profit on day \(day)")
                XCTAssertEqual(shown.sales, now.sales - before.sales, accuracy: 1, "\(co.type) sales on day \(day)")
                checkedWindows += 1
            }

            let oldCards = e.state.liveCompanies.reduce(0) { (sum: Double, co: Company) -> Double in sum + co.activity.estimatedProfit(.week) + e.unbookedTakings(co) }
            if abs(oldCards - e.state.books.profit(.week)) > 1 { oldRuleOff += 1 }
        }
        print("OLD-RULE days where the cards missed the Home figure: \(oldRuleOff) of \(Self.days)")
        XCTAssertEqual(ids.count, opening.count)
        XCTAssertGreaterThan(checkedWindows, 150)
        XCTAssertGreaterThan(oldRuleOff, Self.days / 2, "the old week starts do not add up")
        XCTAssertGreaterThan(e.playerLastSevenDays.sales, 0)
    }

    func testTheFigureNeverRestartsOnAWeekStart() throws {
        var e = try rich("NO", seed: 23)
        let id = ScenarioTests.start(&e, "bakery")
        ScenarioTests.play(&e, days: 45)
        var weekStarts = 0
        for _ in 0..<21 {
            answer(&e)
            _ = e.nextDay()
            let co = try XCTUnwrap(e.state.company(id))
            XCTAssertGreaterThan(e.lastSevenDays(co).sales, 0)
            if e.state.day == 0 {
                weekStarts += 1
                XCTAssertGreaterThan(e.playerLastSevenDays.sales, e.state.books.sales(.week))
                XCTAssertGreaterThanOrEqual(e.playerLastSevenDays.sales, e.unbookedTakings(co))
            }
        }
        XCTAssertEqual(weekStarts, 3)
    }

    func testANewBusinessShowsTheDaysItHas() throws {
        var e = try rich("UK", seed: 7)
        ScenarioTests.play(&e, days: 3)
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in Payments.companyPays(&s, companyID: id, amount: 900, category: "oth", label: "Sign") }
        let first = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(e.lastSevenDays(first).estimatedProfit, soFar(e, first).profit, accuracy: 0.01)
        for _ in 0..<6 {
            _ = e.nextDay()
            let co = try XCTUnwrap(e.state.company(id))
            XCTAssertEqual(e.lastSevenDays(co).estimatedProfit, soFar(e, co).profit, accuracy: 0.01)
        }
        _ = e.nextDay()
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertNotEqual(e.lastSevenDays(co).estimatedProfit, soFar(e, co).profit, accuracy: 1)
    }

    func testAnOldSaveShowsItsLastSevenDaysWithoutASaveStep() throws {
        var e = try rich("UK", seed: 11)
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 50)
        let truth = e
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var record = s.companies[i].value(CompanyKey.dayAccrual).object
            XCTAssertNotNil(record.removeValue(forKey: "pe"))
            s.companies[i].set(CompanyKey.dayAccrual, .object(record))
        }
        let state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        var old = GameEngine(state: state, data: e.data, events: e.events, marketing: e.marketing)
        var full = truth
        for day in 0...8 {
            let a = try XCTUnwrap(old.state.company(id)), b = try XCTUnwrap(full.state.company(id))
            let missing = day < DayAccrual.windowDays ? 10_000.0 : 0.01
            XCTAssertEqual(old.lastSevenDays(a).estimatedProfit, full.lastSevenDays(b).estimatedProfit, accuracy: missing, "day \(day)")
            XCTAssertEqual(old.lastSevenDays(a).sales, full.lastSevenDays(b).sales, accuracy: 0.01, "day \(day)")
            if day == 0 { XCTAssertEqual(old.lastSevenDays(a).estimatedProfit, DayAccrual.dayProfits(a).suffix(7).reduce(0, +), accuracy: 0.01) }
            _ = old.nextDay()
            _ = full.nextDay()
        }
    }
}
