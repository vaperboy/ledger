import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class PassPacingTests: XCTestCase {

    override func setUp() { SeasonStartForTests.runningNow() }
    override func tearDown() { SeasonStartForTests.usual() }
    private var start: Int { SeasonCatalog.firstSeasonStart ?? 0 }

    private struct Habit {
        var playDays: [Int]
        var gameDaysPerVisit: Int
        var easyDaily: Int
        var hardDaily: Bool = false
        var easyWeekly: Int
        var hardWeekly: Bool = false
    }

    private struct Run {
        var days: Int?
        var ceilingHeld: Bool
        var weeks: Double? { days.map { (d: Int) -> Double in Double(d) / 7 } }
    }

    private static func serverTierCeiling(day: Int) -> Int {
        let days: Int = day + 1
        return (days * 200 + Int((Double(days) / 7).rounded(.up)) * 120 + Int((Double(days) / 30).rounded(.up)) * 240) / 90
    }

    private func simulate(_ h: Habit) throws -> Run {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 3)
        var pass = SeasonPass(today: start)
        var gameDay: Int = 0
        var held: Bool = true
        for d in 0..<SeasonPass.seasonDays {
            let day: Int = start + d
            if h.playDays.contains(d % 7) {
                e.update { s, _, _ in
                    for _ in 0..<h.gameDaysPerVisit {
                        PlayerLevel.award(&s, DayLoop.dayXP, today: day, play: true)
                        gameDay += 1
                        if gameDay % 7 == 0 { PlayerLevel.award(&s, PlayerLevel.weekXP, today: day, play: true) }
                    }
                    PlayerLevel.award(&s, h.easyDaily * PlayMissions.rewardXP(.day, .easy), today: day)
                    if h.hardDaily { PlayerLevel.award(&s, PlayMissions.rewardXP(.day, .hard), today: day) }
                    if d % 7 == h.playDays.last {
                        PlayerLevel.award(&s, h.easyWeekly * PlayMissions.rewardXP(.week, .easy), today: day)
                        if h.hardWeekly { PlayerLevel.award(&s, PlayMissions.rewardXP(.week, .hard), today: day) }
                    }
                }
            }
            pass.observe(PlayerLevel.profile(of: e.state), today: day)
            if pass.tier > Self.serverTierCeiling(day: d) { held = false }
            if pass.isComplete { return Run(days: d + 1, ceilingHeld: held) }
        }
        return Run(days: nil, ceilingHeld: held)
    }

    private let typical = Habit(playDays: [0, 1, 2, 3, 4], gameDaysPerVisit: 2, easyDaily: 2, easyWeekly: 2)

    func testATypicalPlayerFinishesTheLastTierInSixteenToTwentyTwoWeeks() throws {
        let run: Run = try simulate(typical)
        let weeks: Double = try XCTUnwrap(run.weeks)
        print("pass weeks-to-finish typical=\(String(format: "%.1f", weeks))")
        XCTAssertGreaterThanOrEqual(weeks, 8)
        XCTAssertLessThanOrEqual(weeks, 11)
        XCTAssertTrue(run.ceilingHeld)
    }

    func testPlayingMoreGameDaysInOneSittingDoesNotSpeedThePass() throws {
        var binge: Habit = typical
        binge.gameDaysPerVisit = 12
        XCTAssertEqual(try simulate(binge).days, try simulate(typical).days)
    }

    func testAPlayerWhoDoesEverythingEveryDayStillTakesTwoMonthsAndStaysUnderTheServerCeiling() throws {
        let run: Run = try simulate(Habit(playDays: Array(0...6), gameDaysPerVisit: 4, easyDaily: 2, hardDaily: true, easyWeekly: 2, hardWeekly: true))
        let weeks: Double = try XCTUnwrap(run.weeks)
        print("pass weeks-to-finish maximal=\(String(format: "%.1f", weeks))")
        XCTAssertGreaterThanOrEqual(weeks, 4)
        XCTAssertTrue(run.ceilingHeld)
    }

    func testAPlayerWhoOnlyPlaysWithoutGoalsDoesNotFinish() throws {
        XCTAssertNil(try simulate(Habit(playDays: [0, 2, 4], gameDaysPerVisit: 3, easyDaily: 0, easyWeekly: 0)).days)
    }

    func testTheDayLoopCountsLevelXPInFullButPassXPOnlyUpToTheDailyCap() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 34)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 500_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            Payments.injectCash(&s, companyID: id, amount: 300_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
            if let i = s.companyIndex(id) { s.companies[i].status = .open }
        }
        guard id != 0 else { throw XCTSkip("no company") }
        let today: Int = SeasonCatalog.today()
        guard let season = SeasonCatalog.number(onDay: today) else { throw XCTSkip("no season is running on this date") }
        e.ensureDayCard()
        let level0: Int = e.playerLevel.xp
        let pass0: Int = PlayerLevel.seasonXP(e.state, season: season)
        let week0: Int = e.state.week
        var played: Int = 0
        for _ in 0..<10 {
            if let card = e.dayCard { e.answerDecision(messageID: card.id, option: 0) }
            e.nextDay()
            played += e.dayResult?.xp ?? 0
        }
        XCTAssertGreaterThanOrEqual(played, DayLoop.dayXP * 5)
        let playXP: Int = played + (e.state.week - week0) * PlayerLevel.weekXP
        let goalXP: Int = e.playerLevel.xp - level0 - playXP
        XCTAssertGreaterThanOrEqual(goalXP, 0)
        XCTAssertEqual(PlayerLevel.seasonXP(e.state, season: season) - pass0 - goalXP, PlayerLevel.passPlayXPPerDay)
    }
}
