import XCTest
import GameCore
import Finance
import Businesses
import Ventures
@testable import Simulation

final class VentureWorldTests: XCTestCase {
    private let computer = OwnerRef.player("cp-NO-1")
    private let stranger = OwnerRef.player("anna")

    private func game(seed: Int = 5) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: seed)
        e.update { s, _, _ in
            Ledger.move(&s, 5_000_000, why: "Test funds")
            var market = s.marketWorld
            market.computerCash["cp-NO-1"] = 500_000
            s.marketWorld = market
        }
        return e
    }

    private func put(_ e: inout GameEngine, id: Int = 1, cash: Double = 100_000, holders: [(OwnerRef, Int)], director: OwnerRef? = nil) {
        e.update { s, _, _ in
            var world = s.ventureWorld
            let table = VentureCapTable(holdings: holders.map { VentureHolding(owner: $0.0, shares: $0.1) })
            world.ventures.append(Venture(id: VentureID(rawValue: id), name: "Test Ventures", homeCountry: "NO", cash: cash, capTable: table, foundedWeek: 0, director: director))
            world.nextID = id + 1
            world.seeded = true
            s.ventureWorld = world
        }
    }

    private func computerCash(_ e: GameEngine) -> Double { e.state.marketWorld.computerCash["cp-NO-1"] ?? 0 }

    func testFoundingPutsMoneyInTheVenturesOwnAccount() throws {
        var e = try game()
        let before = e.state.cash
        let result = e.foundVenture(name: "Harbour Ventures", cash: 50_000)
        XCTAssertTrue(result.isDone, result.words)
        XCTAssertEqual(e.state.cash, before - 50_000, accuracy: 0.01)
        let page = try XCTUnwrap(e.venturePage(try XCTUnwrap(e.ventureRows.first).id))
        XCTAssertEqual(page.cash, 50_000, accuracy: 0.01)
        XCTAssertEqual(page.pricePerShare, e.homeCurrency.rate, accuracy: 1e-9)
        XCTAssertEqual(page.mineShares, Int((50_000 / e.homeCurrency.rate).rounded()))
        XCTAssertEqual(page.minePercent, 100, accuracy: 1e-9)
        XCTAssertTrue(page.youAreBoard)
        XCTAssertEqual(page.owners.map(\.name), ["You"])
    }

    func testFoundingRefusesSmallAmountsEmptyNamesAndMoneyYouLack() throws {
        var e = try game()
        let cash = e.state.cash
        XCTAssertFalse(e.foundVenture(name: "  ", cash: 50_000).isDone)
        XCTAssertFalse(e.foundVenture(name: "Tiny", cash: 10).isDone)
        XCTAssertFalse(e.foundVenture(name: "Big", cash: cash + 1).isDone)
        XCTAssertTrue(e.ventureRows.isEmpty)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.001)
    }

    func testTheStakeCountsInNetWorth() throws {
        var e = try game()
        let before = e.netWorth.total
        e.foundVenture(name: "Harbour Ventures", cash: 200_000)
        XCTAssertEqual(e.netWorth.total, before, accuracy: 1)
        XCTAssertEqual(e.netWorth.exchange, 200_000, accuracy: 1)
    }

    func testBuyingCostsSharesTimesPriceAndPaysTheSeller() throws {
        var e = try game()
        put(&e, holders: [(computer, 100_000)])
        let cash = e.state.cash, theirs = computerCash(e)
        let result = e.buyVentureShares(ventureID: 1, shares: 2_000, pricePerShare: 1.2)
        XCTAssertTrue(result.isDone, result.words)
        XCTAssertEqual(e.state.cash, cash - 2_400, accuracy: 0.001)
        XCTAssertEqual(computerCash(e), theirs + 2_400, accuracy: 0.001)
        let page = try XCTUnwrap(e.venturePage(1))
        XCTAssertEqual(page.mineShares, 2_000)
        XCTAssertEqual(page.onOfferShares, 98_000)
    }

    func testPricesOutsideHalfToDoubleAreRefusedAndNothingMoves() throws {
        var e = try game()
        put(&e, holders: [(computer, 100_000)])
        let cash = e.state.cash
        XCTAssertFalse(e.buyVentureShares(ventureID: 1, shares: 100, pricePerShare: 3).isDone)
        XCTAssertFalse(e.buyVentureShares(ventureID: 1, shares: 100, pricePerShare: 0.4).isDone)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(e.venturePage(1)).mineShares, 0)
    }

    func testYouCannotBuyMoreThanIsOnOfferOrMoreThanYouCanPay() throws {
        var e = try game()
        put(&e, holders: [(computer, 1_000)])
        XCTAssertFalse(e.buyVentureShares(ventureID: 1, shares: 1_001, pricePerShare: 1).isDone)
        put(&e, id: 2, holders: [(computer, 50_000_000)])
        XCTAssertFalse(e.buyVentureShares(ventureID: 2, shares: 20_000_000, pricePerShare: 1).isDone)
    }

    func testSellingPaysSharesTimesPriceFromAnInvestorWhoCanAffordIt() throws {
        var e = try game()
        put(&e, holders: [(e.state.playerOwner, 60_000), (computer, 40_000)])
        let cash = e.state.cash, theirs = computerCash(e)
        let result = e.sellVentureShares(ventureID: 1, shares: 10_000, pricePerShare: 0.9)
        XCTAssertTrue(result.isDone, result.words)
        XCTAssertEqual(e.state.cash, cash + 9_000, accuracy: 0.001)
        XCTAssertEqual(computerCash(e), theirs - 9_000, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(e.venturePage(1)).mineShares, 50_000)
        XCTAssertFalse(e.sellVentureShares(ventureID: 1, shares: 60_000, pricePerShare: 1).isDone)
    }

    func testNoSaleWhenNoInvestorHasTheMoney() throws {
        var e = try game()
        put(&e, holders: [(e.state.playerOwner, 900_000)])
        let cash = e.state.cash
        XCTAssertFalse(e.sellVentureShares(ventureID: 1, shares: 800_000, pricePerShare: 1).isDone)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.001)
    }

    func testADividendWithAMajorityPaysEveryOwnerByShares() throws {
        var e = try game()
        put(&e, holders: [(e.state.playerOwner, 60_000), (computer, 40_000)])
        let cash = e.state.cash, theirs = computerCash(e)
        let result = e.proposeVentureDividend(ventureID: 1, amount: 10_000)
        XCTAssertTrue(result.isDone, result.words)
        XCTAssertEqual(e.state.cash, cash + 6_000, accuracy: 0.001)
        XCTAssertEqual(computerCash(e), theirs + 4_000, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(e.venturePage(1)).cash, 90_000, accuracy: 0.001)
    }

    func testExactlyHalfOfTheSharesDoesNotPassADividend() throws {
        var e = try game()
        put(&e, holders: [(e.state.playerOwner, 30_000), (computer, 20_000), (stranger, 50_000)], director: e.state.playerOwner)
        let cash = e.state.cash
        XCTAssertTrue(e.proposeVentureDividend(ventureID: 1, amount: 10_000).isDone)
        let page = try XCTUnwrap(e.venturePage(1))
        XCTAssertEqual(page.cash, 100_000, accuracy: 0.001)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.001)
        XCTAssertEqual(page.votes.first?.phase, .open)
        XCTAssertEqual(page.votes.first?.yesPercent ?? 0, 50, accuracy: 1e-9)
        XCTAssertEqual(page.votesNeededPercent, 50)
    }

    func testJustOverHalfOfTheSharesPassesADividend() throws {
        var e = try game()
        put(&e, holders: [(e.state.playerOwner, 31_000), (computer, 20_000), (stranger, 49_000)], director: e.state.playerOwner)
        let cash = e.state.cash
        XCTAssertTrue(e.proposeVentureDividend(ventureID: 1, amount: 10_000).isDone)
        XCTAssertEqual(try XCTUnwrap(e.venturePage(1)).cash, 90_000, accuracy: 0.001)
        XCTAssertEqual(e.state.cash, cash + 3_100, accuracy: 0.001)
    }

    func testOnlyTheBoardProposesADividend() throws {
        var e = try game()
        put(&e, holders: [(e.state.playerOwner, 20_000), (computer, 80_000)])
        XCTAssertFalse(e.proposeVentureDividend(ventureID: 1, amount: 1_000).isDone)
        XCTAssertFalse(try XCTUnwrap(e.venturePage(1)).youAreBoard)
    }

    func testYouVoteOnAComputerProposalAndYourVoteCanDecideIt() throws {
        var e = try game()
        let me = e.state.playerOwner
        put(&e, holders: [(me, 31_000), (computer, 20_000), (stranger, 49_000)], director: computer)
        e.update { s, _, _ in
            var world = s.ventureWorld, market = s.marketWorld
            let venture = world.ventures[0]
            guard case .success(let outcome) = VentureDividends.propose(venture: venture, by: computer, amount: 10_000) else { return XCTFail("proposal") }
            s.applyVentureOutcome(outcome, world: &world, market: &market)
            s.ventureWorld = world
            s.marketWorld = market
        }
        var page = try XCTUnwrap(e.venturePage(1))
        let vote = try XCTUnwrap(page.votes.first)
        XCTAssertTrue(vote.youCanVote)
        XCTAssertEqual(vote.phase, .open)
        XCTAssertTrue(vote.words.hasPrefix("Pay out"))
        let cash = e.state.cash
        XCTAssertTrue(e.voteOnVenture(ventureID: 1, voteID: vote.id, approve: true).isDone)
        page = try XCTUnwrap(e.venturePage(1))
        XCTAssertEqual(page.cash, 90_000, accuracy: 0.001)
        XCTAssertEqual(e.state.cash, cash + 3_100, accuracy: 0.001)
        XCTAssertFalse(e.voteOnVenture(ventureID: 1, voteID: vote.id, approve: false).isDone)
    }

    private func advanceWeek(_ e: inout GameEngine) {
        e.update { s, d, c in
            s.week += 1
            PlayerMarketWeek.run(&s, data: d)
            VentureWorldWeek.run(&s, data: d, currency: c.homeCurrency(s))
        }
    }

    func testTheWeekSeedsComputerVenturesTheSameWayForTheSameSeed() throws {
        var a = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 9, computerPlayers: .full)
        var b = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 9, computerPlayers: .full)
        advanceWeek(&a)
        advanceWeek(&b)
        XCTAssertFalse(a.ventureRows.isEmpty)
        XCTAssertLessThanOrEqual(a.ventureRows.count, VentureWorldWeek.computerVentures)
        XCTAssertEqual(a.state.ventureWorld, b.state.ventureWorld)
        for row in a.ventureRows { XCTAssertEqual(row.pricePerShare, a.homeCurrency.rate, accuracy: 1e-6) }
    }

    func testComputerOwnersAskForADividendEveryQuarterAndPayThemselves() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 9, computerPlayers: .full)
        advanceWeek(&e)
        let start = e.state.ventureWorld.ventures.map(\.cash)
        for _ in 0..<VentureWorldWeek.dividendEveryWeeks { advanceWeek(&e) }
        let end = e.state.ventureWorld.ventures.map(\.cash)
        XCTAssertEqual(start.count, end.count)
        XCTAssertTrue(zip(start, end).contains { $0.1 < $0.0 }, "at least one computer venture paid a dividend")
    }

    func testVenturesSurviveASave() throws {
        var e = try game()
        e.foundVenture(name: "Harbour Ventures", cash: 50_000)
        let data = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(back.ventureWorld, e.state.ventureWorld)
    }

    func testSharesAndTheExchangeAreOpenFromLevelOneButBigTradesAreNot() throws {
        let e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5)
        for feature in [LevelFeature.invest, .exchange, .ventures] {
            XCTAssertEqual(FeatureUnlocks.unlockLevel(feature), 1, feature.rawValue)
            XCTAssertTrue(LevelGates.isOpen(feature, e.state), feature.rawValue)
        }
        XCTAssertGreaterThan(FeatureUnlocks.unlockLevel(.bigTrades), 1)
        XCTAssertFalse(LevelGates.isOpen(.bigTrades, e.state))
    }
}
