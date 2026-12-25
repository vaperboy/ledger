import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class ProfitAfterTaxTests: XCTestCase {
    func testThisWeekIsProfitLessTheTaxSetAsideAndEndsTheHistory() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        for _ in 0..<15 { _ = e.nextDay() }
        let before = e.profitNow(.week)
        e.update { s, _, _ in Payments.companyPays(&s, companyID: id, amount: 500, category: "tax", label: "Back taxes") }
        let after = e.profitNow(.week)
        XCTAssertEqual(after.taxSetAside - before.taxSetAside, 500, accuracy: 0.01)
        XCTAssertEqual(after.afterTax, after.beforeTax - after.taxSetAside, accuracy: 0.001)
        XCTAssertEqual(e.profitHistory(.week, count: 12).last, after.afterTax)
        XCTAssertEqual(e.profitHistory(.week, count: 12).count, min(11, e.reports(.week).count) + 1)
    }
}
