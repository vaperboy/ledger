import XCTest
import GameCore
import Finance
import Employees
@testable import Businesses
import Simulation

final class OneMarketWageTests: XCTestCase {
    func testHireTalkAndManagerQuoteTheSameMarketWage() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 11)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { return XCTFail("start") }
        let calm = e.marketWage(role: "barista", companyID: id)
        e.update { s, _, _ in s.economy.demand = 1.4 }
        let co = e.state.company(id)!
        let busy = e.marketWage(role: "barista", companyID: id)
        XCTAssertGreaterThan(busy, calm)
        for role in ["barista", "cook"] {
            XCTAssertEqual(e.marketWage(role: role, companyID: id), Wages.market(role: role, company: co, state: e.state, data: e.data), role)
        }
    }
}
