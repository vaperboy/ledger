import XCTest
import SwiftUI
@testable import Ledger

@MainActor
final class HomeLayoutTests: XCTestCase {
    func testEmptyProfitLineTakesNoChartSpace() {
        let none = MBDayBars.scale([], height: MBDayBars.height)
        XCTAssertEqual(none.above, 0)
        XCTAssertEqual(none.below, 0)
    }

    func testProfitChartIsSmallWhenThereIsALine() {
        let both = MBDayBars.scale([300, -100], height: MBDayBars.height)
        XCTAssertEqual(both.above + both.below, MBDayBars.height, accuracy: 0.01)
        XCTAssertEqual(both.above, both.below * 3, accuracy: 0.01)
        XCTAssertLessThanOrEqual(MBDayBars.height, 128)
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
        let card = WorthCard(cardID: MBSkinCatalog.skin(nil).id, summary: summary(amount, cash: amount), width: width)
        return UIHostingController(rootView: card.fixedSize(horizontal: false, vertical: true)).sizeThatFits(in: CGSize(width: width, height: 10_000))
    }

    func testNetWorthSitsInsideOneTallBankCard() throws {
        let height: CGFloat = size(width: 353, amount: 15_126_729).height
        XCTAssertEqual(height, WorthCard.height(width: 353), accuracy: 1)
        XCTAssertGreaterThanOrEqual(height, 196)
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        let view = try String(contentsOf: app.appendingPathComponent("Features/Home/HomeView.swift"), encoding: .utf8)
        let cards = try String(contentsOf: app.appendingPathComponent("Features/Home/HomeCards.swift"), encoding: .utf8)
        XCTAssertFalse(view.contains("HomeNetWorth"))
        XCTAssertFalse(cards.contains("home-networth"))
        XCTAssertTrue(view.contains("ready: summary.isReady"))
    }

    func testTheCardNeverGrowsPastThePhone() {
        for width: CGFloat in [292, 347, 362, 374, 412] {
            XCTAssertLessThanOrEqual(size(width: width, amount: 9_876_543_210).width, width + 0.5, "card at \(width)")
        }
    }
}
