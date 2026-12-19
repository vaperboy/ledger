import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class BankruptcyRestartTests: XCTestCase {
    private func goBankrupt(_ e: inout GameEngine, prepare: (inout GameEngine, Int) -> Void = { _, _ in }) {
        let id = e.state.companies[0].id
        prepare(&e, id)
        for _ in 0..<(80 * 7) {
            e.ensureDayCard()
            if let card = e.pendingDecision, !card.options.isEmpty { e.deferDecision(messageID: card.id) }
            if e.dayOffer != nil { e.answerDayOffer(take: false) }
            e.nextDay()
            if e.state.isGameOver { break }
        }
    }

    private func start() throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 1, story: .fresh, tradeID: "cafe", companyName: "Test Cafe", tutorial: false)
    }

    func testAShopNobodyRanNamesTheIdleShopFirstOfAtMostThreeCauses() throws {
        var e = try start()
        goBankrupt(&e)
        XCTAssertTrue(e.state.isGameOver)
        let causes = BankruptcyRestart.causes(e.state)
        XCTAssertFalse(causes.isEmpty)
        XCTAssertLessThanOrEqual(causes.count, 3)
        XCTAssertTrue(causes.contains { $0.id == "idle" }, "\(causes.map(\.id))")
        XCTAssertTrue(causes.allSatisfy { !$0.text.isEmpty })
    }

    func testPricesFarAboveTheMarketAreNamed() throws {
        var e = try start()
        goBankrupt(&e) { e, id in _ = e.setAllPrices(companyID: id, multiplier: e.data.balance.priceMultiplier(level: 3)) }
        XCTAssertTrue(e.state.isGameOver)
        let causes = BankruptcyRestart.causes(e.state)
        XCTAssertTrue(causes.contains { $0.id == "price" }, "\(causes.map(\.id))")
    }

    func testRestartKeepsLevelAndLogosAndResetsTheRest() throws {
        var e = try start()
        e.update { s, _, _ in
            PlayerLevel.award(&s, 400)
            s.rest["logos"] = .array([.string("logo.test")])
        }
        goBankrupt(&e)
        XCTAssertTrue(e.state.isGameOver)
        let level = PlayerLevel.info(e.state).level
        XCTAssertGreaterThan(level, 1)
        let fresh = try BankruptcyRestart.restart(from: e, tutorial: false)
        XCTAssertFalse(fresh.state.isGameOver)
        XCTAssertEqual(PlayerLevel.info(fresh.state).level, level)
        XCTAssertEqual(fresh.state.rest["logos"]?.array.first?.string, "logo.test")
        XCTAssertEqual(fresh.state.week, 0)
        XCTAssertEqual(fresh.state.companies.count, 1)
        XCTAssertEqual(fresh.state.companies[0].status, .open)
        XCTAssertGreaterThan(fresh.state.cash, 0)
        XCTAssertEqual(fresh.state.player.name, "T")
        XCTAssertEqual(fresh.state.homeCountryCode, e.state.homeCountryCode)
        XCTAssertEqual(fresh.state.stats.peakNetWorth, 0, accuracy: fresh.netWorth.total + 1)
    }
}
