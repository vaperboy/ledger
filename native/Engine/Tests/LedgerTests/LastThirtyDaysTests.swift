import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class LastThirtyDaysTests: XCTestCase {
    func testThirtyDayFiguresCoverExactlyTheLastThirtyDays() throws {
        var e: GameEngine = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 11)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        let id: Int = ScenarioTests.start(&e, "cafe")
        for _ in 0..<45 { nextDay(&e) }
        var ends: [Double] = []
        for _ in 0..<30 {
            ends.append(DayAccrual.profitSoFar(try XCTUnwrap(e.state.company(id))))
            nextDay(&e)
        }
        let co: Company = try XCTUnwrap(e.state.company(id))
        let figures: BusinessResultFigures = e.lastThirtyDays(co)
        XCTAssertEqual(figures.estimatedProfit, DayAccrual.profitSoFar(co) - ends[0], accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(figures.sales, e.lastSevenDays(co).sales - 0.01)
        XCTAssertEqual(e.companyThirtyDayProfits(companyID: id).count, DayAccrual.monthDays)
        XCTAssertEqual(e.companyThirtyDayProfits(companyID: id).reduce(0, +), figures.estimatedProfit, accuracy: 0.01)
        XCTAssertEqual(e.companyOverviewStats(companyID: id, period: .lastThirtyDays)?.period, "Last 30 days")
    }

    private func nextDay(_ e: inout GameEngine) {
        for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
        _ = e.nextDay()
    }
}
