import AVFoundation
import XCTest
import UIKit
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class DayTurnTests: XCTestCase {
    private func makeStore() async -> GameStore {
        let s = GameStore()
        _ = await s.newGame(name: "Turn", countryCode: "UK")
        return s
    }

    func testNextDayStartsTheTurn() async {
        let s = await makeStore()
        s.nextDay()
        XCTAssertTrue(s.isDayTurning)
        XCTAssertEqual(s.dayTurn.phase, .dusk)
    }

    func testActRefusedWhileComputing() async {
        let s = await makeStore()
        s.nextDay()
        let result: Int? = s.act { (e: inout GameEngine) -> Int in 1 }
        XCTAssertNil(result)
    }

    func testSkipBeforeGateDoesNothing() async {
        let s = await makeStore()
        s.nextDay()
        s.skipDayTurn()
        XCTAssertNotEqual(s.dayTurn.phase, .idle)
    }

    func testTurnEnds() async {
        let s = await makeStore()
        let before: Int = s.engine?.state.day ?? 0
        s.nextDay()
        let deadline = Date().addingTimeInterval(8)
        while s.isDayTurning && Date() < deadline { try? await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertFalse(s.isDayTurning)
        XCTAssertNotEqual(s.engine?.state.day, before)
        XCTAssertFalse(s.events.isHolding)
    }

    func testOnePressMovesTheDateExactlyOneDayAndNeverBack() async throws {
        let s = await makeStore()
        let e0 = try XCTUnwrap(s.engine)
        let start: Int = e0.state.week * 7 + e0.state.day
        var seen: [Int] = [start]
        s.nextDay()
        let deadline = Date().addingTimeInterval(10)
        while s.isDayTurning && Date() < deadline {
            if let e = s.engine {
                let now: Int = e.state.week * 7 + e.state.day
                if now != seen.last { seen.append(now) }
            }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertFalse(s.isDayTurning)
        let e = try XCTUnwrap(s.engine)
        let end: Int = e.state.week * 7 + e.state.day
        if end != seen.last { seen.append(end) }
        XCTAssertEqual(seen, [start, start + 1])
        XCTAssertEqual(NextDayBarSummary.make(e, hold: nil).day, min(7, e.state.day + 1))
    }

    func testTheReportOpenedAgainFromHomeCanBeClosedAgain() async throws {
        let s = await makeStore()
        s.nextDay()
        let deadline = Date().addingTimeInterval(8)
        while s.isDayTurning && Date() < deadline { try? await Task.sleep(nanoseconds: 50_000_000) }
        let report: String = try XCTUnwrap(s.dayReport?.id)
        XCTAssertEqual(s.leaveDayReport(), report)
        XCTAssertNil(s.leaveDayReport())
        s.finishDayReport()
        s.reopenDayReport()
        XCTAssertEqual(s.dayReport?.id, report)
        XCTAssertNil(s.leavingReportID)
        XCTAssertEqual(s.leaveDayReport(), report)
        s.finishDayReport()
        XCTAssertNil(s.dayReport)
    }

    func testAFirstStepPaidByTheDayItselfStillPaysItsGoldOnce() async throws {
        let s = await makeStore()
        s.tutorialFinish(quiet: true)
        var e: GameEngine = try XCTUnwrap(s.engine)
        e.update { state, _, _ in PlayerLevel.award(&state, PlayerLevel.threshold(FirstSteps.experiencedLevel)) }
        s.engine = e
        XCTAssertFalse(RewardLedger.isPaid(e.state, source: .firstStep, key: FirstSteps.Step.nextDay.rawValue))
        var paid: [FirstSteps.Step] = []
        s.firstStepGoldWatch = { paid.append($0) }
        s.nextDay()
        let deadline = Date().addingTimeInterval(10)
        while s.isDayTurning && Date() < deadline { try? await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertEqual(paid.filter { $0 == .nextDay }, [.nextDay])
        s.syncMissions()
        s.applyDay(DayCompute.run(try XCTUnwrap(s.engine), paysDrops: false))
        XCTAssertEqual(paid.filter { $0 == .nextDay }, [.nextDay])
    }

    func testTheCoverPicksTheFilmBySeason() {
        XCTAssertEqual(DayCoverSeason.of(month: 0).filmName, "next-day-winter")
        XCTAssertEqual(DayCoverSeason.of(month: 3).filmName, "next-day-spring")
        XCTAssertEqual(DayCoverSeason.of(month: 6).filmName, "next-day-summer")
        XCTAssertEqual(DayCoverSeason.of(month: 9).filmName, "next-day-autumn")
        XCTAssertEqual(DayCoverSeason.of(month: 11).filmName, "next-day-winter")
    }

    func testAMomentWaitsUntilTheDayReportIsClosed() async throws {
        let s = await makeStore()
        s.tutorialFinish(quiet: true)
        s.nextDay()
        s.events.post(MBEvent(id: "over-report", level: .moment, family: .reward, title: "Trophy", text: ""))
        let deadline = Date().addingTimeInterval(10)
        while s.isDayTurning && Date() < deadline { try? await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertFalse(s.isDayTurning)
        XCTAssertNotNil(s.dayReport)
        XCTAssertNil(s.events.stage)
        s.finishDayReport()
        XCTAssertNotNil(s.events.stage)
    }

    func testNextDayDoesNothingWhileAMomentIsUp() async throws {
        let s = await makeStore()
        s.events.post(MBEvent(id: "up", level: .moment, family: .reward, title: "Trophy", text: ""))
        XCTAssertNotNil(s.events.stage)
        let before: Int = try XCTUnwrap(s.engine).state.day
        s.nextDay()
        XCTAssertFalse(s.isDayTurning)
        XCTAssertFalse(s.isAdvancing)
        XCTAssertEqual(s.engine?.state.day, before)
    }

    func testTheCoverStaysUntilItHasFadedAndThenGoes() async throws {
        let s = await makeStore()
        s.nextDay()
        XCTAssertNotNil(s.dayCover)
        await finishTurn(s)
        XCTAssertNil(s.dayCover)
    }

    func testTheDateTurnsInTheMiddleOfTheCover() {
        XCTAssertGreaterThan(DayCoverTiming.flip(reduceMotion: false), 0.6)
        XCTAssertLessThan(DayCoverTiming.flip(reduceMotion: false), DayCoverTiming.minimum - 0.5)
        XCTAssertLessThan(DayCoverTiming.flip(reduceMotion: true), DayCoverTiming.reduced)
    }

    func testAStoppedFilmNoLongerPlays() {
        let before: Int = NextDayFilmPlayer.playing
        let film = NextDayFilmPlayer(item: AVPlayerItem(asset: AVMutableComposition()))
        film.start()
        film.start()
        XCTAssertEqual(NextDayFilmPlayer.playing, before + 1)
        film.stop()
        film.stop()
        XCTAssertEqual(NextDayFilmPlayer.playing, before)
        XCTAssertEqual(film.player.rate, 0)
    }

    func testTheDayFilmPlaysOnceAndHoldsItsLastFrame() {
        let film = NextDayFilmPlayer(item: AVPlayerItem(asset: AVMutableComposition()))
        XCTAssertFalse(film.player is AVQueuePlayer)
        XCTAssertEqual(film.player.actionAtItemEnd, .pause)
    }

    func testTheDayFilmKeepsMovingWhenTheDayTakesLong() async throws {
        let url: URL = try XCTUnwrap(NextDayFilmFiles.url(for: .spring))
        let view = NextDayFilmView(frame: CGRect(x: 0, y: 0, width: 360, height: 640))
        let first = NextDayFilmPlayer(item: AVPlayerItem(url: url))
        view.play(first, from: url)
        defer { view.stop() }
        try await Task.sleep(for: .seconds(4.5))
        let now: NextDayFilmPlayer = try XCTUnwrap(view.film)
        XCTAssertFalse(now === first)
        XCTAssertGreaterThan(now.player.rate, 0)
    }

    func testTheDayFilmDissolvesBeforeItsEndAndRecovers() {
        XCTAssertEqual(NextDayFilmPlan.step(time: 1, duration: 2.625, rate: 1, stuck: 0, failed: false), .carryOn)
        XCTAssertEqual(NextDayFilmPlan.step(time: 2.1, duration: 2.625, rate: 1, stuck: 0, failed: false), .dissolve)
        XCTAssertEqual(NextDayFilmPlan.step(time: 2.625, duration: 2.625, rate: 0, stuck: 0, failed: false), .dissolve)
        XCTAssertEqual(NextDayFilmPlan.step(time: 1, duration: 2.625, rate: 0, stuck: 0, failed: false), .resume)
        XCTAssertEqual(NextDayFilmPlan.step(time: 1, duration: 2.625, rate: 1, stuck: NextDayFilmPlan.patience, failed: false), .restart)
        XCTAssertEqual(NextDayFilmPlan.step(time: 0, duration: 0, rate: 0, stuck: 0, failed: true), .restart)
    }

    func testTheSkyWithoutAFilmNeverComesToRest() {
        XCTAssertEqual(NextDayFilmPlan.sky(at: 0), 0)
        for second in stride(from: 2.5, through: 12.5, by: 1.0) {
            XCTAssertNotEqual(NextDayFilmPlan.sky(at: second), NextDayFilmPlan.sky(at: second + 0.3))
            XCTAssertLessThanOrEqual(NextDayFilmPlan.sky(at: second), 1)
        }
    }

    private func absoluteDay(_ s: GameStore) -> Int {
        (s.engine?.state.week ?? 0) * 7 + (s.engine?.state.day ?? 0)
    }

    private func finishTurn(_ s: GameStore) async {
        let deadline = Date().addingTimeInterval(10)
        while s.isDayTurning && Date() < deadline { try? await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertFalse(s.isDayTurning)
    }

    private func quietStore() async -> GameStore {
        let s = await makeStore()
        s.tutorialFinish(quiet: true)
        return s
    }

    func testASecondTapOnContinueCannotStartAnotherDay() async throws {
        let s = await quietStore()
        s.nextDay()
        await finishTurn(s)
        XCTAssertNotNil(s.dayReport)
        let day: Int = absoluteDay(s)
        s.finishDayReport()
        s.tapNextDay()
        s.nextDay()
        XCTAssertFalse(s.isDayTurning)
        XCTAssertFalse(s.isAdvancing)
        XCTAssertNil(s.dayCover)
        XCTAssertEqual(absoluteDay(s), day)
        try await Task.sleep(for: .seconds(DayTurnTiming.afterClose + 0.2))
        s.nextDay()
        XCTAssertTrue(s.isDayTurning)
        await finishTurn(s)
        XCTAssertEqual(absoluteDay(s), day + 1)
    }

    func testClosingTheDayReportTwiceDoesItOnce() async {
        let s = await quietStore()
        s.nextDay()
        await finishTurn(s)
        XCTAssertNotNil(s.dayReport)
        s.finishDayReport()
        s.selectTab(.build)
        s.finishDayReport()
        XCTAssertEqual(s.tab, .build)
        XCTAssertFalse(s.isDayTurning)
        XCTAssertNil(s.dayCover)
    }

    private func assertNoDayRuns(_ s: GameStore, at day: Int, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(s.isDayTurning, file: file, line: line)
        XCTAssertFalse(s.isAdvancing, file: file, line: line)
        XCTAssertNil(s.dayCover, file: file, line: line)
        XCTAssertNil(s.turnPayload, file: file, line: line)
        XCTAssertNil(s.pendingHome, file: file, line: line)
        XCTAssertEqual(s.dayTurn.phase, .idle, file: file, line: line)
        XCTAssertEqual(absoluteDay(s), day, file: file, line: line)
    }

    private func closeEveryCard(_ s: GameStore) {
        s.events.surfaceAlarm()
        while let stage = s.events.stage {
            s.events.resolve(stage.id)
            s.events.surfaceAlarm()
        }
    }

    func testAfterContinueNothingStartsAnotherDayByItself() async throws {
        let s = await quietStore()
        s.nextDay()
        await finishTurn(s)
        let day: Int = absoluteDay(s)
        s.finishDayReport()
        closeEveryCard(s)
        try await Task.sleep(for: .seconds(DayCoverTiming.minimum + 1))
        closeEveryCard(s)
        assertNoDayRuns(s, at: day)
        XCTAssertNil(s.dayReport)
    }

    func testAnAlarmShownBeforeTheReportLeavesNoDayRunning() async throws {
        let s = await quietStore()
        s.nextDay()
        s.events.post(MBEvent(id: "lawsuit-first", level: .alarm, family: .reward, title: "Lawsuit", text: ""))
        await finishTurn(s)
        let day: Int = absoluteDay(s)
        XCTAssertNotNil(s.dayReport)
        XCTAssertTrue(s.events.alarmPending)
        s.nextDay()
        s.tapNextDay()
        assertNoDayRuns(s, at: day)
        closeEveryCard(s)
        s.finishDayReport()
        closeEveryCard(s)
        try await Task.sleep(for: .seconds(DayTurnTiming.afterClose + 1))
        closeEveryCard(s)
        assertNoDayRuns(s, at: day)
        XCTAssertNil(s.dayReport)
        XCTAssertNil(s.dayHold)
    }

    func testTheHomeDateWaitsUntilHomeCanBeSeenAndThenRolls() {
        XCTAssertEqual(HomeDateSight(text: "1 Jan", seen: false).rolls(over: ""), "1 Jan")
        XCTAssertNil(HomeDateSight(text: "2 Jan", seen: false).rolls(over: "1 Jan"))
        XCTAssertEqual(HomeDateSight(text: "2 Jan", seen: true).rolls(over: "1 Jan"), "2 Jan")
        XCTAssertEqual(HomeDateSight(text: "5 Feb", seen: true).rolls(over: "2 Feb"), "5 Feb")
        XCTAssertNil(HomeDateSight(text: "2 Jan", seen: true).rolls(over: "2 Jan"))
        XCTAssertNil(HomeDateSight(text: "", seen: true).rolls(over: "2 Jan"))
    }

    func testTheHomeDateComesFromTheGameEvenWhenTheHeaderIsBehind() async throws {
        let s = await quietStore()
        let stale: String = HomeDateSight.words(try XCTUnwrap(s.engine))
        s.nextDay()
        await finishTurn(s)
        s.finishDayReport()
        let e: GameEngine = try XCTUnwrap(s.engine)
        let sight = HomeDateSight.now(engine: e, header: stale, covered: false)
        XCTAssertNotEqual(sight.text, stale)
        XCTAssertEqual(sight.rolls(over: stale), HomeDateSight.words(e))
    }

    func testClosingASheetWhileTheDayRunsShowsNoCardsOverTheFilm() async throws {
        let s = await quietStore()
        s.nextDay()
        s.events.beginTask("sheet")
        s.events.post(MBEvent(id: "held-under-film", level: .moment, family: .reward, title: "Trophy", text: ""))
        s.events.endTask("sheet")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(s.isDayTurning)
        XCTAssertTrue(s.events.isHolding)
        XCTAssertNil(s.events.stage)
        await finishTurn(s)
        s.finishDayReport()
        XCTAssertEqual(s.events.stage?.id, "held-under-film")
    }

    func testEveryPhaseOfTheDayIsEnteredOnceAndInOrder() {
        let turn = MBDayTurn()
        XCTAssertFalse(turn.enter(.posting))
        XCTAssertFalse(turn.enter(.dawn))
        XCTAssertTrue(turn.enter(.dusk))
        XCTAssertFalse(turn.enter(.dusk))
        XCTAssertTrue(turn.enter(.posting))
        XCTAssertFalse(turn.enter(.dusk))
        XCTAssertFalse(turn.enter(.posting))
        XCTAssertTrue(turn.enter(.dawn))
        XCTAssertFalse(turn.enter(.posting))
        XCTAssertTrue(turn.enter(.idle))
        XCTAssertFalse(turn.enter(.idle))
    }

    func testTapsAreShutForAMomentAfterAClose() {
        var taps = DayTapGuard()
        let now = Date()
        XCTAssertFalse(taps.isShut(at: now))
        taps.close(at: now)
        XCTAssertTrue(taps.isShut(at: now.addingTimeInterval(DayTurnTiming.afterClose - 0.05)))
        XCTAssertFalse(taps.isShut(at: now.addingTimeInterval(DayTurnTiming.afterClose + 0.05)))
        XCTAssertFalse(taps.isShut(at: now.addingTimeInterval(-3600)))
    }

    func testClosingAnAlertShutsNextDayForAMoment() {
        let c = MBEventCenter()
        c.post(MBEvent(id: "shut", level: .moment, family: .reward, title: "Trophy", text: ""))
        XCTAssertFalse(c.stageTaps.isShut())
        c.resolve("shut")
        XCTAssertTrue(c.stageTaps.isShut())
    }

    func testATurnSkippedMidWayIsNotFinishedASecondTimeByItsOldTask() async throws {
        let s = await quietStore()
        let day: Int = absoluteDay(s)
        s.nextDay()
        let deadline = Date().addingTimeInterval(10)
        while !s.dayTurn.canSkip && Date() < deadline { try? await Task.sleep(nanoseconds: 5_000_000) }
        s.skipDayTurn()
        XCTAssertNil(s.dayCover)
        try await Task.sleep(for: .seconds(DayCoverTiming.minimum + 1))
        XCTAssertNil(s.dayCover)
        XCTAssertFalse(s.isDayTurning)
        XCTAssertEqual(s.dayTurn.phase, .idle)
        XCTAssertEqual(absoluteDay(s), day + 1)
    }

    func testADaySlowToWorkOutKeepsOneStillCoverAndMovesOneDay() async throws {
        let s = await quietStore()
        let start: GameEngine = try XCTUnwrap(s.engine)
        let day: Int = absoluteDay(s)
        s.isAdvancing = true
        s.beginDayTurn()
        let cover: DayCover? = s.dayCover
        try await Task.sleep(for: .seconds(DayCoverTiming.minimum + 2))
        XCTAssertEqual(s.dayCover, cover)
        XCTAssertEqual(absoluteDay(s), day)
        s.arrive(DayTurnPayload.make(DayCompute.run(start, paysDrops: false), local: HomeLocal.current(start), seasonReady: 0))
        await finishTurn(s)
        XCTAssertNil(s.dayCover)
        XCTAssertEqual(absoluteDay(s), day + 1)
    }

    func testTheWeekEndMovesExactlyOneDayPerTap() async throws {
        let s = await quietStore()
        for _ in 0..<8 {
            s.events.surfaceAlarm()
            while let stage = s.events.stage {
                s.events.resolve(stage.id)
                s.events.surfaceAlarm()
            }
            try await Task.sleep(for: .seconds(DayTurnTiming.afterClose + 0.1))
            guard s.dayHold == nil else { break }
            let day: Int = absoluteDay(s)
            s.nextDay()
            await finishTurn(s)
            XCTAssertEqual(absoluteDay(s), day + 1)
            XCTAssertNil(s.dayCover)
            s.finishDayReport()
        }
        XCTAssertGreaterThanOrEqual(s.engine?.state.week ?? 0, 1)
    }

    func testTimeInTheBackgroundDoesNotCountAsAStalledDay() {
        var watch = DayTurnWatch()
        watch.pass(DayTurnTiming.stall * 100)
        XCTAssertFalse(watch.stalled)
        for _ in 0..<Int(DayTurnTiming.stall / DayTurnTiming.longestTick) + 2 { watch.pass(DayTurnTiming.longestTick) }
        XCTAssertTrue(watch.stalled)
    }

    func testEveryWaitOfTheCoverHasAHardEnd() {
        XCTAssertEqual(DayCoverTiming.remaining(shownFor: -100_000, reduceMotion: false), DayCoverTiming.minimum)
        XCTAssertEqual(DayCoverTiming.remaining(shownFor: 100_000, reduceMotion: false), DayCoverTiming.afterDay)
        XCTAssertEqual(DayCoverTiming.remaining(shownFor: 0, reduceMotion: false), DayCoverTiming.minimum)
        XCTAssertEqual(DayCoverTiming.remaining(shownFor: 100_000, reduceMotion: true), 0)
    }

    func testTheNewDateStaysOnScreenAfterASlowDay() {
        XCTAssertGreaterThanOrEqual(DayCoverTiming.remaining(shownFor: 30, reduceMotion: false), 0.6)
    }
}
