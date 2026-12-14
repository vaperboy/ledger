import XCTest
@testable import Ledger

@MainActor
final class HomeLayoutTests: XCTestCase {
    func testEmptyProfitLineTakesNoChartSpace() {
        XCTAssertEqual(HomeProfitCard.chartHeight(points: 0), 0)
        XCTAssertEqual(HomeProfitCard.chartHeight(points: 1), 0)
    }

    func testProfitChartIsSmallWhenThereIsALine() {
        XCTAssertEqual(HomeProfitCard.chartHeight(points: 2), HomeProfitCard.chartHeight)
        XCTAssertLessThanOrEqual(HomeProfitCard.chartHeight, 64)
    }

    func testContentBelowTheBarIsLiftedAboveIt() {
        XCTAssertEqual(MBClearsTabBarModifier.overlap(bottomEdge: 852, barTop: 770), 90)
        XCTAssertEqual(MBClearsTabBarModifier.overlap(bottomEdge: 700, barTop: 770), 0)
        XCTAssertEqual(MBClearsTabBarModifier.overlap(bottomEdge: 852, barTop: nil), 0)
    }
}
