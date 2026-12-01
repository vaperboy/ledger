import XCTest
import GameCore
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class MarketCloseMemoryTests: XCTestCase {
    func testFilledOrderIsFoundFromClosingLines() throws {
        var e = try GameEngine.showcase(wealthy: true)
        let row = try XCTUnwrap(e.exchangeMarket.first { (r: ExchangeRow) -> Bool in r.id == PublicExchange.worldIndex })
        let placed = e.placeExchangeOrder(instrument: PublicExchange.worldIndex, side: .buy, shares: 1, limit: row.high)
        guard case .placed(let id) = placed else { return XCTFail("order refused") }
        let before = ExchangeBoardSummary.make(e)
        let previous = MarketCloseMemory(lastRun: before.lastRun, orders: MarketCloseMemory.seen(before))
        var days = 0
        while ExchangeBook(e.state).lastRun == before.lastRun && days < 14 {
            _ = e.nextDay()
            days += 1
        }
        let after = ExchangeBoardSummary.make(e)
        XCTAssertGreaterThan(after.lastRun, before.lastRun)
        let fills = MarketCloseMemory.fills(previous: previous, summary: after)
        XCTAssertEqual(fills.map { (o: MarketCloseMemory.SeenOrder) -> Int in o.id }, [id])
    }
}
