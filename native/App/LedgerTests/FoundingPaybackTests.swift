import XCTest
import GameCore
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class FoundingPaybackTests: XCTestCase {
    private func draft() -> NewCompanyDraft { NewCompanyDraft(tradeID: "", cityID: "city", name: "", pick: nil) }

    func testTheRebuildKeyFollowsWhatTheEstimatorShows() {
        XCTAssertEqual(FoundingRefresh.key(draft: draft(), cash: 90_000, shown: "a"), FoundingRefresh.key(draft: draft(), cash: 90_000, shown: "a"))
        XCTAssertNotEqual(FoundingRefresh.key(draft: draft(), cash: 90_000, shown: "a"), FoundingRefresh.key(draft: draft(), cash: 90_000, shown: "b"))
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

    func testChoosingBuyDoesNotCloseThePlaceStepWhenNothingRefusesIt() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        var draft = NewCompanyDraft(tradeID: "cafe", cityID: city, name: "", pick: nil)
        let standard: Int = try XCTUnwrap(draft.plan(e)).standardIndex
        draft.pick = NewCompanyPlan.Pick(listingIndex: standard, buy: true)
        let size: Double = try XCTUnwrap(draft.size(e))
        let pick = try XCTUnwrap(draft.plan(e)?.pick ?? draft.pick)
        let refusal = e.premisesChoiceRefusal(FoundingOrder(tradeID: "cafe", cityID: city, size: size, name: nil, pick: pick, choices: draft.choices))
        let summary = FoundCompanySummary.make(e, draft: draft, estimates: [:])
        XCTAssertEqual(summary.placeBlocks, refusal != nil && refusal != .notEnoughCash)
    }

    func testAVeryLongPaybackIsSaidInPlainWords() {
        XCTAssertEqual(StartText.weeks(1030, 3674), "over 5 years")
        XCTAssertEqual(StartText.weeks(200, 400), "200 weeks to over 5 years")
        XCTAssertEqual(StartText.weeks(20, 30), "20 to 30 weeks")
    }

    func testWarmComputesTheChosenTradeAndAtMostTwelve() async throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let estimator = StartEstimator()
        let city: String = e.state.player.cityID
        let chosen = try XCTUnwrap(e.startableRows(cityID: city).filter { $0.isFunded }.last?.tradeID)
        estimator.warm(e, cityID: city, chosen: chosen)
        var waited = 0
        while !estimator.shown.hasSuffix("true") && waited < 900 {
            try await Task.sleep(nanoseconds: 100_000_000)
            waited += 1
        }
        XCTAssertNotNil(estimator.cached(e, chosen, city))
        XCTAssertLessThanOrEqual(estimator.done.count, StartWarm.most)
    }
}
