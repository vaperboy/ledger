import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class BalanceAuditTests: XCTestCase {
    private func exchangeGame() throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5, story: .fresh, tradeID: "kiosk")
        e.update { s, _, _ in
            Ledger.move(&s, 5_000_000, why: "Test funds")
            var b = ExchangeBook(s)
            PublicExchange.ensureServerStocks(s, &b)
            b.write(to: &s)
        }
        return e
    }

    private func closeWeek(_ e: inout GameEngine) {
        e.update { s, _, ctx in
            s.week += 1
            s.day = 1
            PublicExchange.runDay(&s, context: ctx, companyValue: { _ in nil })
        }
    }

    private func nav(_ e: GameEngine) -> Double { ExchangeBook(e.state).instruments[PublicExchange.worldIndex]?.nav ?? 0 }

    func testServerShareFillsNeverBeatTheValuePerShare() throws {
        var e = try exchangeGame()
        guard case .placed = e.placeExchangeOrder(instrument: PublicExchange.worldIndex, side: .buy, shares: 200, limit: nav(e) * 1.2) else { return XCTFail("buy refused") }
        closeWeek(&e)
        let pos = try XCTUnwrap(ExchangeBook(e.state).positions[PublicExchange.worldIndex])
        XCTAssertEqual(pos.shares, 200)
        XCTAssertGreaterThanOrEqual(pos.cost, 200 * nav(e) - 1, "a buy pays at least the value per share")
        let cash0 = e.state.cash
        guard case .placed = e.placeExchangeOrder(instrument: PublicExchange.worldIndex, side: .sell, shares: 200, limit: nav(e) * 0.8) else { return XCTFail("sell refused") }
        closeWeek(&e)
        XCTAssertLessThanOrEqual(e.state.cash - cash0, 200 * nav(e) + 1, "a sale receives at most the value per share")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testPatientLimitOrdersCannotHarvestTheDailyWobble() throws {
        var e = try exchangeGame()
        e.update { s, _, _ in
            var b = ExchangeBook(s)
            PublicExchange.ensureServerStocks(s, &b)
            let n = b.instruments[PublicExchange.worldIndex]?.nav ?? 100
            b.positions[PublicExchange.worldIndex] = ExchangePosition(instrument: PublicExchange.worldIndex, shares: 1000, cost: 1000 * n, since: 0)
            b.write(to: &s)
        }
        let n0 = nav(e)
        XCTAssertGreaterThan(n0, 0)
        let start = e.state.cash + 1000 * n0
        for _ in 0..<80 {
            let held = ExchangeBook(e.state).positions[PublicExchange.worldIndex]?.shares ?? 0
            _ = e.placeExchangeOrder(instrument: PublicExchange.worldIndex, side: .buy, shares: 500, limit: nav(e) * 0.9985)
            if held >= 500 { _ = e.placeExchangeOrder(instrument: PublicExchange.worldIndex, side: .sell, shares: 500, limit: nav(e) * 1.0015) }
            closeWeek(&e)
        }
        let held = ExchangeBook(e.state).positions[PublicExchange.worldIndex]?.shares ?? 0
        let end = e.state.cash + Double(held) * nav(e)
        XCTAssertLessThanOrEqual(end, start + 1, "buying low and selling high around a fixed value per share must not pay: \(end - start)")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testABoxCashPrizeIsPaidOncePerOpeningThroughTheLedger() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 3, story: .fresh, tradeID: "kiosk")
        let cash0 = e.state.cash
        XCTAssertNotNil(e.claimBoxMoney(1_000, claimID: "open-1"))
        XCTAssertNil(e.claimBoxMoney(1_000, claimID: "open-1"))
        XCTAssertNil(e.claimBoxMoney(BoxOdds.moneyCap + 1, claimID: "open-2"))
        XCTAssertGreaterThan(e.state.cash, cash0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testPaidBoxesAndAuctionsNeverPayOutMoreGoldThanTheyTake() {
        for kind in BoxKind.allCases { XCTAssertTrue(BoxOdds.isFair(kind), "\(kind)") }
        for price in [10, 100, 1_000, 25_000] { XCTAssertGreaterThanOrEqual(AuctionRules.fee(forSale: price), 1); XCTAssertLessThan(AuctionRules.proceeds(forSale: price), price) }
    }

    private func supplyGame() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 777)
        let id = ScenarioTests.start(&e, "grocery")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].set("lastW", .object(["cogs": .number(4000), "units": .number(100), "cap": .number(200)]))
        }
        return (e, id)
    }

    func testCrowdStartupSharesAreNotPricedFarAboveWhatTheyAreWorth() {
        let plan = CrowdStartupRules.Plan(cost: 900_000, founderPutIn: 300_000)
        let sold = CrowdStartupRules.maxInvestorPercent(plan)
        XCTAssertLessThan(sold, 49)
        XCTAssertGreaterThanOrEqual(sold / 100 * plan.cost, plan.investorTarget * 0.6, "investors get at least 60% of what they pay in value at launch")
        XCTAssertLessThanOrEqual(CrowdStartupRules.stageMultiples.last ?? 0, 1.6)
        XCTAssertGreaterThanOrEqual(CrowdStartupRules.stageMultiples.first ?? 0, 1.0)
    }

    func testAShopLeftOnItsDefaultsGetsTheFullFirstYearDemand() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7, story: .fresh, tradeID: "cafe", companyName: "C")
        let co = try XCTUnwrap(e.state.companies.first)
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        let demand = DemandModel.compute(co, bd, World(state: e.state, data: e.data))
        XCTAssertEqual(demand.parts.first { $0.name == "firstYear" }?.value, e.data.balance.firstYear.demandMultiplier(week: 0))
    }
}
