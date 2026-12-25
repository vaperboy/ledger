import XCTest
import GameCore
import Finance
import Countries
@testable import Businesses
@testable import Simulation

final class StartPaybackTests: XCTestCase {
    private func firstRunGame(_ country: String) throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: country, playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
    }

    func testEveryChoosableTradeCanBeGivenAPaybackFigure() throws {
        for country in ["UK", "NO", "US"] {
            let e = try firstRunGame(country)
            let choosable = e.tradePickerRows().filter { $0.blocked == nil && $0.isFunded && $0.startUpCost != nil }
            XCTAssertFalse(choosable.isEmpty, country)
            for row in choosable {
                XCTAssertNotNil(e.startFacts(tradeID: row.tradeID), "\(country) \(row.tradeID) would read Working out payback for ever")
            }
        }
    }

    func testTrialRunsSetTheBusinessUpSoThatItOpens() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 1, story: .loan)
        let facts = try XCTUnwrap(e.startFacts(tradeID: "handy"))
        let estimate = StartEstimate(facts: facts, runs: e.startJob(facts).run())
        XCTAssertNotNil(estimate.paybackHigh)
        XCTAssertFalse(estimate.someNeverPayBack)
    }

    func testOnlyTradesThatPayBackInTimeAreSuggested() throws {
        let e = try firstRunGame("UK")
        let facts = try XCTUnwrap(e.startFacts(tradeID: "handy"))
        func estimate(_ weeklyRates: [Double]) -> StartEstimate {
            let runs = weeklyRates.map { StartRuns.Run(firstMonth: 0, weeklyRate: $0, lostMoneyAtWeek12: false, ranOut: false) }
            return StartEstimate(facts: facts, runs: StartRuns(runs: runs, closeReturn: 0))
        }
        let quick = estimate([facts.payNow / 20])
        let slow = estimate([facts.payNow / 1030, facts.payNow / 3674])
        let never = estimate([facts.payNow / 20, -1])
        XCTAssertEqual(StartEstimate.suggestions([slow, never, quick]), [quick])
        XCTAssertEqual(StartEstimate.suggestions([slow, never]), [])
        let years = estimate([facts.payNow / 250])
        XCTAssertEqual(StartEstimate.suggestions([years, estimate([facts.payNow / 270])]), [years])
    }

    func testThePlayersOwnCostsDoNotChangeATradeEstimate() throws {
        var plain = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .loan)
        plain.update { s, _, _ in s.openingCash += 50_000_000; Ledger.move(&s, 50_000_000) }
        var burdened = plain
        burdened.update { s, _, _ in
            var loan = Loan(raw: [:])
            loan.id = 900_001; loan.kind = "personal"; loan.name = "Home loan"
            loan.balance = 40_000_000; loan.originalAmount = 40_000_000
            loan.termMonths = 120; loan.startWeek = s.week; loan.monthlyPayment = 600_000
            s.loans.append(loan)
        }
        func runs(_ e: GameEngine) throws -> StartRuns { e.startJob(try XCTUnwrap(e.startFacts(tradeID: "handy"))).run() }
        XCTAssertEqual(try runs(burdened), try runs(plain))
    }

    func testEveryTradeTheCardsOfferHasAnEstimateRunning() throws {
        let e = try firstRunGame("UK")
        let offered = Set(e.tradePickerRows().filter { $0.blocked == nil && $0.isFunded && $0.startUpCost != nil }.map { $0.tradeID })
        let estimated = Set(e.startableRows().filter { $0.isFunded }.map { $0.tradeID })
        XCTAssertEqual(offered.subtracting(estimated), [], "choosable trades the estimate never covers")
    }
}
