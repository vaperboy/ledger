import XCTest
import GameCore
@testable import Simulation

final class StartWarmTests: XCTestCase {
    private func game() throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
    }

    private func estimate(_ facts: StartFacts, _ tradeID: String, weeks: Double) -> StartEstimate {
        var f = facts
        f.tradeID = tradeID
        let run = StartRuns.Run(firstMonth: 0, weeklyRate: weeks > 0 ? f.payNow / weeks : -1, lostMoneyAtWeek12: false, ranOut: false)
        return StartEstimate(facts: f, runs: StartRuns(runs: [run], closeReturn: 0))
    }

    func testThePageIsOnlyRebuiltWhenWhatItShowsChanges() throws {
        let facts = try XCTUnwrap(try game().startFacts(tradeID: "handy"))
        var done: [StartEstimate] = []
        var shown: Set<String> = [StartWarm.visible(done, chosen: "t5", finished: false)]
        for n in 0..<StartWarm.most {
            done.append(estimate(facts, "t\(n)", weeks: n < 3 ? 20 : 0))
            shown.insert(StartWarm.visible(done, chosen: "t5", finished: false))
        }
        shown.insert(StartWarm.visible(done, chosen: "t5", finished: true))
        XCTAssertEqual(shown.count, 4)
    }

    func testAnEstimateIsKeptForTheWeekAndCityWhateverTheCash() throws {
        let key = StartWarm.key(week: 4, tradeID: "handy", cityID: "a")
        XCTAssertEqual(key, "handy|a|4")
        XCTAssertNotEqual(key, StartWarm.key(week: 5, tradeID: "handy", cityID: "a"))
        XCTAssertNotEqual(key, StartWarm.key(week: 4, tradeID: "handy", cityID: "b"))
    }

    func testTheChosenTradeComesFirstAndAtMostTwelveAreQueued() throws {
        let e = try game()
        let desk = StartTrialDesk(e)
        let city = e.state.player.cityID
        let funded = e.startableRows(cityID: city).filter { $0.isFunded }.map { $0.tradeID }
        let chosen = try XCTUnwrap(funded.last)
        let queue = desk.queue(cityID: city, chosen: chosen)
        XCTAssertEqual(queue.first, chosen)
        XCTAssertEqual(queue.count, min(StartWarm.most, funded.count))
        XCTAssertEqual(Set(queue).count, queue.count)
    }

    func testWarmingStopsOnceThreeTradesQualify() throws {
        let facts = try XCTUnwrap(try game().startFacts(tradeID: "handy"))
        let two = [estimate(facts, "a", weeks: 20), estimate(facts, "b", weeks: 20), estimate(facts, "c", weeks: 0)]
        XCTAssertFalse(StartWarm.isSettled(two))
        XCTAssertTrue(StartWarm.isSettled(two + [estimate(facts, "d", weeks: 20)]))
    }

    func testARichPlayersTrialWorldHasNoMoneyFlowsOfItsOwn() throws {
        var bare = try GameEngine.showcase(wealthy: true, board: true).state
        StartTrialWorld.strip(&bare)
        let e = try GameEngine.showcase(wealthy: true, board: true)
        var w = GameEngine(state: bare, data: e.data, events: e.events, marketing: e.marketing)
        let before = w.state.cash
        for _ in 0..<(StartSimulationJob.weeks * 7) { w.nextDay() }
        XCTAssertEqual(w.state.cash, before, accuracy: 1)
    }
}
