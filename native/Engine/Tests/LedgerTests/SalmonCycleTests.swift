import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class SalmonCycleTests: XCTestCase {
    private func engine(trade: String, weeks: Int) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 777)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 80_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6 + 3_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        for _ in 0..<(weeks * 7) { e.nextDay() }
        return (e, id)
    }

    func testAHarvestCyclePaysForItself() throws {
        var (e, id) = try engine(trade: "salmon", weeks: 0)
        let start = e.state.cash
        var revenue = 0.0, costs = 0.0, harvests: [Int] = []
        for week in 0 ..< 190 {
            for _ in 0 ..< 7 { e.nextDay() }
            let last = try XCTUnwrap(e.state.company(id)).lastWeek
            revenue += last.revenue
            costs += last.cogs
            if last.revenue > 0 { harvests.append(week) }
        }
        XCTAssertEqual(try XCTUnwrap(e.state.company(id)).status, .open)
        XCTAssertGreaterThanOrEqual(harvests.count, 3)
        XCTAssertGreaterThan(revenue, costs)
        XCTAssertGreaterThan(e.state.cash, start)
    }
}
