import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class MoneyLoopLongRunTests: XCTestCase {
    private func run(_ code: String, seed: Int, answer: Bool) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: seed, story: .fresh, tradeID: "cafe", companyName: "Test Cafe")
        for day in 0..<364 {
            if answer { for m in e.openDecisions where !m.options.isEmpty { _ = e.answer(messageID: m.id, option: 0) } }
            e.nextDay()
            if day % 91 == 90 { XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(code) seed \(seed) day \(day): cash moved without a ledger entry \(Ledger.gaps(e.state))") }
            if e.state.isGameOver { break }
        }
        return e
    }

    func testPassiveYearLeavesNoCashWithoutALedgerEntry() throws {
        for (code, seed) in [("UK", 1), ("NO", 2), ("DE", 3)] {
            let e = try run(code, seed: seed, answer: false)
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(code) seed \(seed): \(Ledger.gaps(e.state))")
        }
    }

    func testYearOfAnsweringEveryDecisionWithTheFirstOptionLeavesNoCashWithoutALedgerEntry() throws {
        for (code, seed) in [("UK", 4), ("NO", 5), ("DE", 6)] {
            let e = try run(code, seed: seed, answer: true)
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(code) seed \(seed): \(Ledger.gaps(e.state))")
        }
    }

    func testYearWithTheMarketTradedEveryWeekLeavesNoCashWithoutALedgerEntry() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7, story: .fresh, tradeID: "cafe", companyName: "Test Cafe")
        e.update { s, _, _ in Ledger.move(&s, 5_000_000, why: "Test funds") }
        for day in 0..<364 {
            if day % 7 == 0 {
                _ = e.buyInvestment(.fund, symbol: "idx", amount: 10_000)
                e.sellInvestment(.fund, symbol: "idx", fraction: 0.5)
                _ = e.claimBoxMoney(100, claimID: "b\(day)")
                _ = e.claimMoneyPack(MoneyPacks.free.id, claimID: "f\(day)")
            }
            e.nextDay()
        }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }
}
