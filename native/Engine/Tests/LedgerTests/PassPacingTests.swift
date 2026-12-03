import XCTest
import GameCore
@testable import Simulation

final class PassPacingTests: XCTestCase {
    private var start: Int { SeasonCatalog.firstSeasonStart ?? 0 }

    private var easyDailyMissionXP: Int {
        let easy: [PlayMissions.Def] = PlayMissions.pool(.day).filter { (d: PlayMissions.Def) -> Bool in d.tier == .easy }
        let mean: Double = Double(easy.reduce(0) { (n: Int, d: PlayMissions.Def) -> Int in n + PlayMissions.rewardXP(minutes: d.minutes) }) / Double(max(1, easy.count))
        return Int(mean.rounded()) * PlayMissions.Period.day.easyCount
    }

    private var hardDailyMissionXP: Int {
        let hard: [PlayMissions.Def] = PlayMissions.pool(.day).filter { (d: PlayMissions.Def) -> Bool in d.tier == .hard }
        let mean: Double = Double(hard.reduce(0) { (n: Int, d: PlayMissions.Def) -> Int in n + PlayMissions.rewardXP(minutes: d.minutes) }) / Double(max(1, hard.count))
        return Int(mean.rounded()) * PlayMissions.Period.day.hardCount
    }

    private struct Habit {
        var playDays: [Int]
        var dailyGoal: Bool
        var easyMissions: Bool
        var hardMission: Bool = false
    }

    private func finishDay(_ habit: Habit) throws -> Int? {
        var e = try GameEngine.newGame(countryCode: "NO", playerName: "T", seed: 3)
        var pass = SeasonPass(today: start)
        let perVisit: Int = (habit.dailyGoal ? PlayerLevel.dailyXP : 0) + (habit.easyMissions ? easyDailyMissionXP : 0) + (habit.hardMission ? hardDailyMissionXP : 0)
        for d in 0..<SeasonPass.seasonDays {
            let day: Int = start + d
            if habit.playDays.contains(d % 7) {
                e.update { s, _, _ in PlayerLevel.award(&s, perVisit, today: day) }
                if d % 7 == habit.playDays[0] { e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.weekXP, today: day) } }
            }
            pass.observe(PlayerLevel.profile(of: e.state), today: day)
            if pass.isComplete { return d + 1 }
        }
        return nil
    }

    func testAPlayerWhoPlaysAFewDaysAWeekReachesTheLastTierByTheEndOfTheSeason() throws {
        let days: Int = try XCTUnwrap(finishDay(Habit(playDays: [0, 2, 4], dailyGoal: true, easyMissions: true)))
        XCTAssertLessThanOrEqual(days, SeasonPass.seasonDays)
        XCTAssertGreaterThanOrEqual(days, SeasonPass.seasonDays * 3 / 4, "a few days a week should use most of the season")
    }

    func testADailyPlayerFinishesPremiumWellBeforeTheSeasonEnds() throws {
        let days: Int = try XCTUnwrap(finishDay(Habit(playDays: Array(0...6), dailyGoal: true, easyMissions: true)))
        XCTAssertGreaterThanOrEqual(days, 50)
        XCTAssertLessThanOrEqual(days, SeasonPass.seasonDays / 2)
    }

    func testAPlayerWhoOnlyTakesTheDailyGoalDoesNotFinish() throws {
        XCTAssertNil(try finishDay(Habit(playDays: [0, 2, 4], dailyGoal: true, easyMissions: false)))
    }

    func testNobodyFinishesInTheFirstThreeWeeks() throws {
        let days: Int = try XCTUnwrap(finishDay(Habit(playDays: Array(0...6), dailyGoal: true, easyMissions: true, hardMission: true)))
        XCTAssertGreaterThanOrEqual(days, 21)
    }
}
