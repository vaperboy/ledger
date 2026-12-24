import AVFoundation
import XCTest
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
        let cover = DayCover.make(try XCTUnwrap(s.engine))
        var stage = DayCoverStage()
        stage.follow(cover)
        XCTAssertTrue(stage.running)
        stage.clear()
        XCTAssertEqual(stage.shown, cover)
        stage.follow(nil)
        XCTAssertFalse(stage.running)
        XCTAssertEqual(stage.shown, cover)
        stage.clear()
        XCTAssertNil(stage.shown)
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
}
