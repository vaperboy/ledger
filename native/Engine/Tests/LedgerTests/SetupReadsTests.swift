import XCTest
import GameCore
import Businesses
@testable import Simulation

final class SetupReadsTests: XCTestCase {
    func testASettingUpBusinessReadsZeroSalesAndProfitAcrossTrades() throws {
        var checked = 0
        for trade in ["cafe", "bakery", "factory", "farm", "handy", "ecommerce"] {
            var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 41)
            guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID, quickSetup: false) else { continue }
            for _ in 0..<35 { _ = e.nextDay() }
            guard e.state.company(id)?.status == .setup else { continue }
            checked += 1
            let r = try XCTUnwrap(e.businessResults(companyID: id))
            for figures in [r.lastSevenDays, r.month, r.year] {
                XCTAssertEqual(figures.sales, 0, trade)
                XCTAssertLessThanOrEqual(figures.estimatedProfit, 0, trade)
            }
            XCTAssertEqual(e.state.company(id)?.lastWeekRevenue ?? 0, 0, trade)
        }
        XCTAssertGreaterThanOrEqual(checked, 4)
    }
}

extension SetupReadsTests {
    func testSettingUpABusinessNeverRaisesNetWorth() throws {
        var checked = 0
        for trade in ["cafe", "bakery", "factory", "farm", "handy", "ecommerce"] {
            var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 41)
            let before = Valuation.netWorth(e.state, trades: e.data.catalog).total
            guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID, quickSetup: false) else { continue }
            _ = e.quickSetupWithinBudget(companyID: id)
            let after = Valuation.netWorth(e.state, trades: e.data.catalog).total
            checked += 1
            XCTAssertLessThanOrEqual(after, before + 1, trade)
        }
        XCTAssertGreaterThanOrEqual(checked, 4)
    }
}
