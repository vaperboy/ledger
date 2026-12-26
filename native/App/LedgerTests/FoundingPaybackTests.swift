import XCTest
import GameCore
@testable import Simulation
import Businesses
@testable import Ledger

@MainActor
final class FoundingPaybackTests: XCTestCase {
    func testEveryChoosableTradeCardShowsAPaybackOnceItsEstimateIsDone() async throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let estimator = StartEstimator()
        let city: String = e.state.player.cityID
        let funded: [String] = e.startableRows(cityID: city).filter { $0.isFunded }.map { $0.tradeID }
        XCTAssertFalse(funded.isEmpty)
        for id in funded { _ = await estimator.estimate(e, tradeID: id, cityID: city) }
        let summary = StartTradeSummary.make(e, cityID: city, starts: [], estimates: estimator.done)
        for t in summary.trades where t.choosable {
            XCTAssertNotNil(t.payback, "\(t.id) still reads Working out payback")
        }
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

    func testNoTradeMarkedLowCostCostsMoreThanOneThatIsNot() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        let trades = StartTradeSummary.make(e, cityID: city, starts: [], estimates: [:]).trades.filter { $0.choosable }
        let dearestLow: Double = try XCTUnwrap(trades.filter { $0.lowCost }.compactMap { $0.cost }.max())
        let cheapestOther: Double = try XCTUnwrap(trades.filter { !$0.lowCost }.compactMap { $0.cost }.min())
        XCTAssertLessThanOrEqual(dearestLow, cheapestOther)
    }

    func testTheCardSaysLowCostByThePriceItShows() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let summary = StartTradeSummary.make(e, cityID: e.state.player.cityID, starts: [], estimates: [:])
        var choice: TradeChoice = try XCTUnwrap(summary.trades.first { $0.choosable })
        choice.pill = .lowCost
        choice.lowCost = false
        XCTAssertEqual(TradeCardWords.tag(choice), "Needs care")
        choice.pill = .care
        choice.lowCost = true
        XCTAssertEqual(TradeCardWords.tag(choice), "Low cost")
        choice.pill = .easier
        XCTAssertEqual(TradeCardWords.tag(choice), "Easier start")
        choice.pill = nil
        XCTAssertNil(TradeCardWords.tag(choice))
    }

    func testAPlayerWhoCanFundNoTradeIsNotLeftWaitingForPrices() {
        XCTAssertFalse(TradeListWords.loading([]))
    }

    private func source(_ path: String) throws -> String {
        let app: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: app.appendingPathComponent("Features/Founding/" + path), encoding: .utf8)
    }

    func testEveryStepAfterTheFirstHasTheHeaderArrowAndTheSwipe() throws {
        let screen: String = try source("StartCompanyScreen.swift")
        XCTAssertTrue(screen.contains("showsBack: step != .registered)"))
        XCTAssertTrue(screen.contains(".mbBack(backMove == .leave ? nil : { back() })"))
        XCTAssertTrue(screen.contains(".swipeBackEnabled(canStep: { backMove != .leave }, step: { back() })"))
        for step in [StartCompanyScreen.Step.name, .sign] {
            XCTAssertNotEqual(FoundingBack.from(step, seeingAll: false, hasFirstChoices: false), .leave)
        }
    }

    func testEveryStepHasOneLookAndTheBarBelongsToThePage() throws {
        let screen: String = try source("StartCompanyScreen.swift")
        XCTAssertTrue(screen.contains(".mbPageLook(MBAppLook.city)"))
        XCTAssertFalse(screen.contains("MB.groundDeep"))
    }

    func testOnlyABusinessWithPremisesIsAskedForAShopSign() {
        XCTAssertFalse(ShopLook.asksForSign("home"))
        XCTAssertFalse(ShopLook.asksForSign("none"))
        XCTAssertFalse(ShopLook.asksForSign(nil))
        XCTAssertTrue(ShopLook.asksForSign("shop"))
    }

    func testAServiceTradeDoesNotPromiseBulkOrders() {
        for id in ["cleaning", "security", "staffing", "plumber", "electrician", "webdev", "mktg"] {
            let words: String = SalesChannelWords.pitch(.business, tradeID: id).lowercased()
            XCTAssertFalse(words.contains("bulk"), id)
            XCTAssertFalse(words.contains("deliver"), id)
        }
    }

}
