import XCTest
import GameCore
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class FoundingPaybackTests: XCTestCase {
    private func draft() -> NewCompanyDraft { NewCompanyDraft(tradeID: "", cityID: "city", name: "", pick: nil) }

    func testEveryFinishedEstimateChangesTheRebuildKey() {
        var keys: Set<String> = []
        for done in 0...12 { keys.insert(FoundingRefresh.key(draft: draft(), cash: 90_000, estimatesDone: done)) }
        XCTAssertEqual(keys.count, 13, "an estimate that finishes between multiples of four would never reach the trade cards")
    }

    func testEveryChoosableTradeCardShowsAPaybackOnceItsEstimateIsDone() async throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let estimator = StartEstimator()
        let city: String = e.state.player.cityID
        let funded: [String] = e.startableRows(cityID: city).filter { $0.isFunded }.map { $0.tradeID }
        XCTAssertFalse(funded.isEmpty)
        for id in funded { _ = await estimator.estimate(e, tradeID: id, cityID: city) }
        let summary = FoundCompanySummary.make(e, draft: NewCompanyDraft(tradeID: "", cityID: city, name: "", pick: nil), estimates: estimator.done)
        for t in summary.trades where t.choosable {
            XCTAssertNotNil(t.payback, "\(t.id) still reads Working out payback")
        }
    }

    func testAVeryLongPaybackIsSaidInPlainWords() {
        XCTAssertEqual(StartText.weeks(1030, 3674), "over 5 years")
        XCTAssertEqual(StartText.weeks(200, 400), "200 weeks to over 5 years")
        XCTAssertEqual(StartText.weeks(20, 30), "20 to 30 weeks")
    }

    func testWarmSplitsEveryTradeIntoALaneOnce() {
        let ids: [String] = (0..<11).map { "t\($0)" }
        let lanes: [[String]] = StartEstimator.split(ids, lanes: StartEstimator.lanes)
        XCTAssertEqual(lanes.count, StartEstimator.lanes)
        XCTAssertEqual(lanes.flatMap { $0 }.sorted(), ids.sorted())
    }

    func testWarmFillsEveryFundedTrade() async throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let estimator = StartEstimator()
        let city: String = e.state.player.cityID
        let funded: Int = e.startableRows(cityID: city).filter { $0.isFunded }.count
        estimator.warm(e, cityID: city)
        var waited = 0
        while estimator.done.count < funded && waited < 600 {
            try await Task.sleep(nanoseconds: 100_000_000)
            waited += 1
        }
        XCTAssertEqual(estimator.done.count, funded)
    }
}
