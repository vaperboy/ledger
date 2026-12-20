import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class NetWorthOnceADayTests: XCTestCase {
    func testTheDayTurnReadsOneNetWorthAndThePlayerReadsItLive() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 11)
        let trades = e.data.catalog
        e.update { s, _, _ in
            Valuation.recordDayNetWorth(&s, trades: trades)
            let before = Valuation.netWorth(s, trades: trades).total
            Ledger.move(&s, 5_000, why: "Test funds")
            XCTAssertEqual(Valuation.netWorth(s, trades: trades).total, Valuation.measureNetWorth(s, trades: trades, forGoals: false).total, "outside the turn the reading is live")
            s.transient.simulatingWeek = true
            XCTAssertEqual(Valuation.netWorth(s, trades: trades).total, before, "inside the turn the day reading is used")
            XCTAssertNotEqual(Valuation.netWorth(s, trades: trades, forGoals: true).total, before + 1, "goal readings are never cached")
            s.day += 1
            XCTAssertEqual(Valuation.netWorth(s, trades: trades).total, Valuation.measureNetWorth(s, trades: trades, forGoals: false).total, "a new day reads live until it is recorded")
            s.transient.simulatingWeek = false
        }
    }
}
