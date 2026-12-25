import XCTest
import GameCore
import Finance
@testable import Events
@testable import Businesses
@testable import Simulation

final class GroupYearGoalTests: XCTestCase {
    private func group() throws -> GameEngine {
        var e = try ScenarioTests.engine("UK", seed: 11)
        open(&e, cafes: 2)
        return e
    }

    private func open(_ e: inout GameEngine, cafes: Int) {
        for _ in 0..<cafes { XCTAssertGreaterThan(ScenarioTests.start(&e, "cafe"), 0) }
        e.update { s, _, _ in for i in s.companies.indices { s.companies[i].status = .open } }
    }

    func testTwoOrThreeGoalsCanBePickedOnceAYear() throws {
        var e = try group()
        XCTAssertTrue(e.groupYearGoals().canPick)
        XCTAssertEqual(e.groupYearGoals().options.filter(\.boardAsks).count, 1)
        XCTAssertFalse(e.setYearGoals([.grow]))
        XCTAssertTrue(e.setYearGoals([.grow, .noLosers]))
        XCTAssertFalse(e.setYearGoals([.grow, .country]))
        XCTAssertEqual(Set(e.groupYearGoals().picked.map(\.kind)), [.grow, .noLosers])
    }

    func testAReachedGoalLiftsEveryGoodNameAndUnlocksAMark() throws {
        var e = try group()
        XCTAssertTrue(e.setYearGoals([.grow, .country]))
        open(&e, cafes: 2)
        let before = e.state.companies.map(\.reputation)
        e.closeYearGoals()
        let result = try XCTUnwrap(e.groupYearGoals().result)
        XCTAssertEqual(result.goals.filter(\.done).map(\.kind), [.grow])
        XCTAssertEqual(result.points, 2)
        XCTAssertEqual(result.unlocked.count, 1)
        XCTAssertTrue(e.ownedLogos().contains(result.unlocked[0]))
        XCTAssertEqual(e.state.companies.map(\.reputation), before.map { min(100, $0 + 2) })
        XCTAssertTrue(e.groupYearGoals().picked.isEmpty)
    }

    func testAMissedGoalCostsNothing() throws {
        var e = try group()
        XCTAssertTrue(e.setYearGoals([.grow, .country]))
        let before = e.state.companies.map(\.reputation)
        let cash = e.state.cash
        e.closeYearGoals()
        XCTAssertEqual(try XCTUnwrap(e.groupYearGoals().result).reached, 0)
        XCTAssertEqual(e.state.companies.map(\.reputation), before)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertTrue(e.ownedLogos().isEmpty)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testOnlyAReachedGoalPutsItsTrophyOnTheShelfOnce() throws {
        var e = try group()
        XCTAssertTrue(e.setYearGoals([.grow, .country]))
        open(&e, cafes: 2)
        e.closeYearGoals()
        e.closeYearGoals()
        let won = Trophies.entries(e.state).filter { $0.id.hasPrefix("yg_") && $0.reachedWeek != nil }
        XCTAssertEqual(won.map(\.id), [YearGoalKind.grow.trophyID])
        XCTAssertEqual(Celebrations.pending(e.state).filter { $0.kind == "trophy" && $0.title == won.first?.name }.count, 1)
        XCTAssertEqual(Set(YearGoalKind.allCases.map(\.trophyID)), Set(Trophies.all.map(\.id).filter { $0.hasPrefix("yg_") }))
    }

    func testAClosedGoalRemembersWhereYouGot() throws {
        var e = try group()
        XCTAssertTrue(e.setYearGoals([.grow, .country]))
        open(&e, cafes: 2)
        e.closeYearGoals()
        let goals = try XCTUnwrap(e.groupYearGoals().result).goals
        XCTAssertEqual(goals.first { $0.kind == .grow }?.got, 4)
        XCTAssertEqual(goals.first { $0.kind == .country }?.got, 0)
    }

    private func notices(_ e: GameEngine) -> [AwayNotice] {
        e.awayNotices(pass: PassStanding(season: 1, tier: 0, ready: 0), today: 100).filter { $0.page == .group }
    }

    func testReachedLateAndYearEndAreEachToldWithTheirOwnKeys() throws {
        var e = try group()
        XCTAssertTrue(e.setYearGoals([.grow, .country]))
        XCTAssertTrue(notices(e).isEmpty)
        open(&e, cafes: 2)
        let year = e.groupYearGoals().year
        XCTAssertEqual(notices(e).map(\.keys), [["yg.\(year).grow"]])
        e.update { s, _, _ in while GameCalendar.year(week: s.week + GameEngine.yearGoalWarningWeeks) == year { s.week += 1 } }
        XCTAssertEqual(notices(e).map(\.title), ["Year goal reached", "Year goals at risk"])
        e.update { s, _, _ in while GameCalendar.year(week: s.week) == year { s.week += 1 } }
        e.update { s, _, _ in s.week -= 1 }
        e.closeYearGoals()
        e.update { s, _, _ in s.week += 1 }
        XCTAssertEqual(notices(e).map(\.keys), [["yg.\(year).end"]])
        e.markYearGoalResultSeen()
        XCTAssertTrue(notices(e).isEmpty)
    }

    func testAManagerAskIsToldOnce() throws {
        var e = try group()
        let inbox = { (e: GameEngine) -> [AwayNotice] in e.awayNotices(pass: PassStanding(season: 1, tier: 0, ready: 0), today: 100).filter { $0.page == .inbox } }
        XCTAssertTrue(inbox(e).isEmpty)
        e.update { s, _, _ in s.postEvent(kind: MessageKind.ask, from: "Your managers", title: "Budgets to approve", body: "b", tone: "n", status: "open",
                                          options: [.option("Approve them", "The managers like a budget they made.")]) }
        XCTAssertEqual(inbox(e).map(\.title), ["Your manager needs a decision"])
    }

    func testAGoalRecordFromAnOldSaveStillLoads() throws {
        let old = Data(#"{"kind":"grow","title":"Run 4 companies","target":4,"done":true}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(YearGoalRecord.self, from: old).got)
    }

    func testAnOldSaveHasNoYearGoals() throws {
        var e = try group()
        e.update { s, _, _ in s.rest["gyg"] = nil }
        let loaded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertNil(loaded.rest["gyg"])
        XCTAssertTrue(e.groupYearGoals().picked.isEmpty)
        XCTAssertNil(e.groupYearGoals().result)
    }
}
