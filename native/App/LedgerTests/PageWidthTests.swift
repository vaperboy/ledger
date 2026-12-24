import XCTest
import SwiftUI
import Simulation
@testable import Ledger

@MainActor
final class PageWidthTests: XCTestCase {
    private let widths: [CGFloat] = [320, 375, 390, 402, 440]

    private func assertFits<V: View>(_ view: V, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        for width in widths {
            let size = UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 10_000))
            XCTAssertLessThanOrEqual(size.width, width + 0.5, "\(name) at \(width)", file: file, line: line)
        }
    }

    func testBankShortcutsAndCurveFit() {
        let items: [MBShortcut] = ["Pay tax", "Loans", "Statements", "Repay"].map { (t: String) -> MBShortcut in
            MBShortcut(id: t, title: t, icon: .document, action: {})
        }
        assertFits(BankShortcuts(items: items), "bank shortcuts")
        assertFits(BankCurve(points: [1, 4, 2, 8], texts: [], selection: .constant(nil)), "bank curve")
    }

    func testMarketSearchAndFiltersFit() {
        assertFits(MarketSearchBar(query: .constant(""), placeholder: "Search machines, vehicles and places", filterOn: true, filter: {}), "market search")
        assertFits(MarketFilterSheet(category: .constant(nil), sort: .constant(MarketSort.allCases[0]), recentOnly: .constant(false),
                                     onlineOnly: .constant(true), countryName: "Bosnia and Herzegovina", chooseCountry: {}), "market filters")
    }

    func testAirStaySearchAndCategoriesFit() {
        let kinds: [AirStayCategory] = StayKind.allCases.map { (k: StayKind) -> AirStayCategory in
            AirStayCategory(id: k.rawValue, title: k.rawValue, icon: k.icon, selected: k == .shops, pick: {})
        }
        assertFits(AirStayCategoryTabs(items: kinds), "stay categories")
        assertFits(AirStaySearchPill(query: .constant(""), hint: "Llanfairpwllgwyngyll and 12 more"), "stay search")
        assertFits(AirStayPhoto(source: nil, badge: "Fits The Extraordinarily Long Harbour Coffee Company"), "stay photo")
    }

    func testARankRowWithALongNameAndAMoveFits() {
        let line = RankRowLine(id: "a", rank: 128, name: "Maximiliana Vandersteen-Oyelaran Holdings", value: 12_400_000_000, valueText: "£12,400,000,000",
                               isYou: false, avatar: .name("Maximiliana", isYou: false), showsFigure: true, moved: -14)
        assertFits(RankRow(line: line, tradingResult: false), "rank row")
    }
}
