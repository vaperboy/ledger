import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class MissionPaceTests: XCTestCase {
    private func shop(_ trades: [String], seed: Int = 41, played: Int) throws -> (GameEngine, [Int]) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        var ids: [Int] = []
        e.update { s, data, ctx in
            Ledger.move(&s, 2_000_000_000, why: "Test funds")
            for trade in trades {
                guard case .success(let id) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) else { continue }
                Payments.injectCash(&s, companyID: id, amount: 100_000_000)
                _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
                if let i = s.companyIndex(id) { s.companies[i].status = .open; s.companies[i].openedWeek = s.week }
                ids.append(id)
            }
        }
        play(&e, days: played)
        return (e, ids)
    }

    private func play(_ e: inout GameEngine, days: Int) {
        for _ in 0..<days {
            if let c = e.dayCard { e.answerDecision(messageID: c.id, option: 0) }
            e.orderWhatIsShort()
            e.nextDay()
        }
    }

    private func unfinished(_ e: inout GameEngine) -> (offered: Int, left: [String]) {
        let defs: [PlayMissions.Def] = PlayMissions.available(.day, e.state, e.data).filter { $0.metric == "rev" || $0.metric == "profit" }
        var rows: [JSONValue] = defs.map { PlayMissions.entry($0, e.state, e.data, e.homeCurrency) }
        for _ in 0..<7 {
            play(&e, days: 1)
            for i in rows.indices {
                let made: Double = PlayMissions.reading(rows[i]["rk"].string, e.state, e.data) - rows[i]["b"].double
                rows[i]["x"] = .number(max(rows[i]["x"].double, made))
            }
        }
        let left: [String] = zip(defs, rows).filter { $0.1["x"].double < $0.1["n"].double }
            .map { "\($0.0.id) \(Int($0.1["x"].double)) of \(Int($0.1["n"].double))" }
        return (defs.count, left)
    }

    func testEveryDailyGoalInThePoolAsksForAWeekOfPressesAtMost() {
        for d in PlayMissions.pool(.day) {
            if d.metric == "rev" { XCTAssertTrue((1...3).contains(Int(d.days)), d.id) }
            else if d.metric == "profit" { XCTAssertTrue((1...5).contains(Int(d.days)), d.id) }
            else { XCTAssertLessThanOrEqual(d.target, 3, d.id) }
        }
    }

    func testAWeeklyGoalAsksForNoMoreThanFiveDaysOfPlayADay() {
        for d in PlayMissions.pool(.week) where d.metric == "rev" || d.metric == "profit" {
            XCTAssertLessThanOrEqual(d.days, 35, d.id)
        }
    }

    func testEveryDailyMoneyGoalOfAStarterShopIsFinishedWithinSevenPlayedDays() throws {
        var offered = 0
        for trade in TradeUnlocks.starterIDs {
            for age in [3, 14, 35] {
                var (e, ids) = try shop([trade], played: age)
                XCTAssertEqual(ids.count, 1, trade)
                let run = unfinished(&e)
                offered += run.offered
                XCTAssertEqual(run.left, [], "\(trade) after \(age) days")
            }
        }
        XCTAssertGreaterThan(offered, 60)
    }

    func testEveryDailyMoneyGoalOfAMidGameGroupIsFinishedWithinSevenPlayedDays() throws {
        for seed in [41, 7] {
            var (e, ids) = try shop(["cafe", "cleaning", "webdev", "kiosk", "factory", "resrent"], seed: seed, played: 28)
            XCTAssertEqual(ids.count, 6)
            let run = unfinished(&e)
            XCTAssertGreaterThan(run.offered, 12)
            XCTAssertEqual(run.left, [], "seed \(seed)")
        }
    }

    func testTakingsMoveAGoalOnTheFirstPlayedDayOfANewShop() throws {
        var (e, _) = try shop(["cafe"], played: 1)
        let before: Double = PlayMissions.reading("rev|all", e.state, e.data)
        play(&e, days: 1)
        XCTAssertGreaterThan(PlayMissions.reading("rev|all", e.state, e.data), before)
    }

    func testABusinessThatHasNeverTakenMoneyGetsNoMoneyGoal() throws {
        let (e, _) = try shop(["wholesale"], played: 3)
        XCTAssertTrue(PlayMissions.available(.day, e.state, e.data).allSatisfy { $0.metric != "rev" })
    }

    func testAGoalSavedBeforeTakingsCountedDailyKeepsItsOldCount() throws {
        var (e, _) = try shop(["cafe"], played: 3)
        let booked: Double = PlayMissions.reading("rev|all", e.state, e.data, booked: true)
        XCTAssertEqual(PlayMissions.reading("rev|all", e.state, e.data), booked, accuracy: 1, "every played day is booked on its own day, so both counts start level")
        let today = 740_000
        let old: JSONValue = .object(["id": .string("o"), "t": .string("easy"), "rk": .string("rev|all"), "n": .number(1_000_000_000),
                                      "x": .number(0), "b": .number(booked), "ti": .string("Old"), "c": .number(0)])
        e.update { s, d, c in
            s.rest[PlayMissions.storeKey] = .object(["pk": .string("p"), "d": .object(["i": .number(Double(today)), "l": .array([old, old, old]), "k": .array([])])])
            s.rest["ldr"] = nil
            PlayMissions.sync(&s, data: d, currency: c.homeCurrency(s), today: today)
        }
        XCTAssertTrue(PlayMissions.entries(e.state, .day, today: today).allSatisfy { $0.progress == 0 })
    }
}
