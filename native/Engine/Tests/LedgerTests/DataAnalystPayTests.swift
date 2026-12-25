import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class DataAnalystPayTests: XCTestCase {
    func testADataAnalystIsPaidOnceAMonth() throws {
        var e = try ScenarioTests.engine("UK", seed: 11)
        var hired = false
        e.update { s, data, _ in
            let p = MarketMap.dataAnalystCandidates(&s, count: 1, data: data)[0]
            hired = MarketMap.hireDataAnalyst(&s, personID: p.id, monthlyWage: p.askingMonthlyWage * 2, data: data) == .ok
        }
        XCTAssertTrue(hired)
        let cash = e.state.cash
        e.update { s, data, _ in Headquarters.monthly(&s, data: data) }
        XCTAssertEqual(e.state.cash, cash, "the market analyst pay run already pays the analyst")
        e.update { s, data, _ in MarketMap.payAnalysts(&s, data: data) }
        XCTAssertLessThan(e.state.cash, cash)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }
}
