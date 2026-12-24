import XCTest
import GameCore
@testable import Ledger

@MainActor
final class InvestStyleTests: XCTestCase {
    private func position(_ id: String, _ kind: MarketUI.AssetClass, sellable: Bool = true) -> MarketUI.Position {
        MarketUI.Position(id: id, owner: .player, ownerName: "You", assetClass: kind, assetID: nil, name: id, symbol: "", engineUnits: 1, price: 1,
                          cost: 0, costKnown: false, value: 1, pnl: 0, pnlShare: nil, pnlWeek: 0, pnlToday: 0, allocation: 1, history: [],
                          risk: "", sellable: sellable, sellNote: nil, wholeOnly: false)
    }

    func testEveryChartPointHasADateAndTheCurrentWeekIsNow() {
        let dates: [String] = InvestChart.dates([4, 5, 6], now: 6)
        XCTAssertEqual(dates.count, 3)
        XCTAssertEqual(dates.last, "Now")
        XCTAssertNotEqual(dates.first, dates[1])
        XCTAssertEqual(InvestChart.axis([6], now: 6), [])
        XCTAssertEqual(InvestChart.axis(Array(0...30), now: 30).count, 3)
        XCTAssertEqual(InvestChart.axis(Array(0...30), now: 30).last, "Now")
    }

    func testTheWeekShareIsAgainstLastWeeksValue() throws {
        let share: Double = try XCTUnwrap(InvestFigures.weekShare(change: 10, value: 110))
        XCTAssertEqual(share, 0.1, accuracy: 0.000_001)
        XCTAssertNil(InvestFigures.weekShare(change: 0, value: 0))
    }

    func testSellOffersOnlyWhatCanBeSoldHere() {
        let all = [position("a", .fund), position("b", .managed), position("c", .crypto, sellable: false), position("pe:7", .privateEquity)]
        XCTAssertEqual(InvestFigures.sellable(all).map { $0.id }, ["a", "pe:7"])
        XCTAssertEqual(InvestFigures.sellKind(all[0]), .sellPosition(positionID: "a"))
        XCTAssertEqual(InvestFigures.sellKind(all[3]), .fundSale(fundID: 7))
    }
}
