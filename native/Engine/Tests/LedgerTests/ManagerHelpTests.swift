import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class ManagerHelpTests: XCTestCase {
    private func losingCafe(seed: Int = 5) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        let cands = try XCTUnwrap(e.searchManagers(companyID: id))
        XCTAssertEqual(e.hireManager(personID: cands[0].id, companyID: id, monthlyWage: cands[0].askingMonthlyWage * 1.2), .ok)
        e.hireOpeningTeam(companyID: id)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            let m = GameCalendar.monthIndex(week: s.week)
            s.companies[i].activityHistory = (1...6).map { ActivityMonth(monthIndex: m - 7 + $0, revenue: 100_000, profit: -65_000) }
        }
        return (e, id)
    }

    private func desk(_ e: GameEngine, _ id: Int) throws -> ManagerDesk { try XCTUnwrap(e.managerDesk(companyID: id)) }

    func testAManagerWhoIsBehindAndAsksNothingStillGivesThePlayerThingsToDo() throws {
        let (e, id) = try losingCafe()
        let d = try desk(e, id)
        XCTAssertFalse(d.onTrack)
        XCTAssertTrue(d.asks.isEmpty)
        XCTAssertEqual(d.help.map(\.kind), [.budget, .time, .target])
        for h in d.help {
            XCTAssertFalse(h.title.isEmpty)
            XCTAssertFalse(h.detail.isEmpty)
        }
    }

    func testMoreMoneyRaisesWhatTheManagerMaySpend() throws {
        var (e, id) = try losingCafe()
        let before = try desk(e, id)
        XCTAssertTrue(e.giveManagerHelp(companyID: id, kind: .budget))
        let after = try desk(e, id)
        XCTAssertGreaterThanOrEqual(after.authority, .withinBudget)
        XCTAssertGreaterThanOrEqual(after.weeklyBudget, before.weeklyBudget)
        XCTAssertTrue(after.weeklyBudget > before.weeklyBudget || before.authority == .asksFirst)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testMoreTimeKeepsTheNextMonthEndFromCountingAgainstTheManager() throws {
        var (e, id) = try losingCafe()
        let mood = ManagerModel.mood(try XCTUnwrap(e.state.company(id)))
        XCTAssertTrue(e.giveManagerHelp(companyID: id, kind: .time))
        let until = try XCTUnwrap(try desk(e, id).timeUntilWeek)
        XCTAssertGreaterThanOrEqual(until, e.state.week + ManagerModel.timeWeeks)
        XCTAssertTrue(GameCalendar.isMonthEnd(week: until))
        XCTAssertGreaterThan(ManagerModel.mood(try XCTUnwrap(e.state.company(id))), mood)
        XCTAssertFalse(try desk(e, id).help.contains { $0.kind == .time })
        XCTAssertFalse(e.giveManagerHelp(companyID: id, kind: .time))

        func judged(_ state: GameState, graced: Bool) -> (mood: Double, bad: Double) {
            var s = state
            guard let i = s.companyIndex(id) else { return (0, 0) }
            if !graced { s.companies[i].set(ManagerModel.timeKey, .null) }
            s.week = until
            let month = GameCalendar.monthIndex(week: s.week)
            var record = ManagerTargets.record(s.companies[i])
            record["m"] = .object(["mi": .number(Double(month)), "by": .string("you"), "n": .string("You"), "k3": .string("aware"), "from3": .number(0),
                                   "T": .object(["rev": .number(1e12), "profit": .number(1e12), "aware": .number(100)])])
            ManagerTargets.put(&s, i, record)
            s.companies[i].activityHistory.append(ActivityMonth(monthIndex: month, revenue: 1, profit: -1))
            ManagerTargets.weekly(&s, data: e.data)
            let co = s.companies[i]
            return (ManagerModel.mood(co), ManagerTargets.record(co)["bad"].double)
        }
        let before = ManagerModel.mood(try XCTUnwrap(e.state.company(id)))
        let with = judged(e.state, graced: true), without = judged(e.state, graced: false)
        XCTAssertEqual(with.mood, before)
        XCTAssertLessThan(without.mood, before)
        XCTAssertEqual(with.bad, 0)
        XCTAssertEqual(without.bad, 1)
    }

    func testAnEasierTargetIsHalfWayFromTodayAndStillAStepForward() throws {
        var (e, id) = try losingCafe()
        let before = try XCTUnwrap(try desk(e, id).targets.first { $0.id == "profit" })
        XCTAssertLessThan(before.now, before.target)
        XCTAssertTrue(e.giveManagerHelp(companyID: id, kind: .target))
        let after = try XCTUnwrap(try desk(e, id).targets.first { $0.id == "profit" })
        XCTAssertLessThan(after.target, before.target)
        XCTAssertGreaterThan(after.target, after.now)
        XCTAssertEqual(after.target, (before.now + before.target) / 2, accuracy: abs(before.now) * 0.05)
    }

    func testACompanyOnTargetOffersNoHelp() throws {
        var (e, id) = try losingCafe()
        e.setProfitTarget(companyID: id, amount: -1_000_000)
        e.setRatingTarget(companyID: id, rating: 1)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set(ManagerModel.actionsKey, .array([]))
        }
        let d = try desk(e, id)
        if d.onTrack { XCTAssertTrue(d.help.isEmpty) }
        XCTAssertTrue(d.targets.first { $0.id == "profit" }?.onTrack == true)
        XCTAssertFalse(d.help.contains { $0.kind == .target })
    }
}

final class ManagerHelpOldSaveTests: XCTestCase {
    func testASaveMadeBeforeTheHelpStillLoadsWithNoTimeGiven() throws {
        var state = try Golden.state("save_cafe_week15")
        let data = try ScenarioTests.engine().data
        let index = try XCTUnwrap(state.companies.indices.first)
        let id = state.companies[index].id
        XCTAssertTrue(state.companies[index].value(ManagerModel.timeKey).isNull)
        XCTAssertNil(ManagerModel.timeUntil(state.companies[index], week: state.week))
        if state.companies[index].managerID == nil {
            let person = try XCTUnwrap(state.people.keys.sorted().first)
            state.companies[index].set("mgr", .number(Double(person)))
        }
        let desk = try XCTUnwrap(ManagerModel.desk(state, companyID: id, data: data))
        XCTAssertNil(desk.timeUntilWeek)
        if !desk.onTrack { XCTAssertTrue(desk.help.contains { $0.kind == .time }) }
        let books = "\(Ledger.gaps(state))"
        XCTAssertTrue(ManagerModel.giveHelp(&state, companyID: id, kind: .time, data: data))
        XCTAssertNotNil(ManagerModel.timeUntil(state.companies[index], week: state.week))
        XCTAssertEqual("\(Ledger.gaps(state))", books)
    }
}
