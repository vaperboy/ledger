import XCTest
import SwiftUI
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
        XCTAssertEqual(MBClearsTabBarModifier<EmptyView>.overlap(bottomEdge: 852, barTop: 770), 90)
        XCTAssertEqual(MBClearsTabBarModifier<EmptyView>.overlap(bottomEdge: 700, barTop: 770), 0)
        XCTAssertEqual(MBClearsTabBarModifier<EmptyView>.overlap(bottomEdge: 852, barTop: nil), 0)
    }
}

@MainActor
final class HomeWorthCardTests: XCTestCase {
    private func summary(_ amount: Double, cash: Double) -> MBGlossCardSummary {
        MBGlossCardSummary(label: "Net worth", amount: amount, currency: MBSample.currency, change: amount / 10, changeShare: 0.1,
                           changeCaption: "in 30 days", cash: cash, digits: "0116", spoken: "Net worth")
    }

    private func size(width: CGFloat, amount: Double) -> CGSize {
        let card = WorthCard(cardID: MBSkinCatalog.skin(nil).id, summary: summary(amount, cash: amount), width: width, openRecords: {}, openBank: {})
        return UIHostingController(rootView: card.fixedSize(horizontal: false, vertical: true)).sizeThatFits(in: CGSize(width: width, height: 10_000))
    }

    func testNetWorthSitsInASlimCard() {
        let height: CGFloat = size(width: 362, amount: 123_456_789).height
        XCTAssertGreaterThanOrEqual(height, WorthCard.lowest)
        XCTAssertLessThanOrEqual(height, WorthCard.highest + 1)
        XCTAssertLessThan(height, 362 / BankCardFace.ratio)
    }

    func testTheCardNeverGrowsPastThePhone() {
        for width: CGFloat in [292, 347, 362, 374, 412] {
            XCTAssertLessThanOrEqual(size(width: width, amount: 9_876_543_210).width, width + 0.5, "card at \(width)")
        }
    }
}
