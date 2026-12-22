import XCTest
import SwiftUI
import Simulation
@testable import Ledger

@MainActor
final class LargeTextLayoutTests: XCTestCase {
    private let width: CGFloat = 390

    private func size<V: View>(_ view: V, width: CGFloat) -> CGSize {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 10_000))
    }

    func testRowStacksInsteadOfBreakingWordsAtTheLargestText() {
        let row = MBRow(title: "Bank balance", chevron: true) {
            Text("£16,119,883").mbText(.rowFigure).fixedSize()
        }
        .environment(\.dynamicTypeSize, .accessibility5)
        XCTAssertLessThan(size(row, width: width).height, 400)
    }

    func testAPriceButtonWrapsInsteadOfCuttingThePrice() {
        func button() -> some View {
            Button("Try free, then $24.99/year") {}
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .environment(\.mbButtonWraps, true)
        }
        XCTAssertGreaterThan(size(button(), width: 180).height, size(button(), width: 700).height)
    }

    func testFundManagerPageHasSomethingOnIt() throws {
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tradeID: "cafe")
        let store = GameStore()
        store.engine = engine
        let card = FundManagerCard(engine: engine).environment(store)
        XCTAssertGreaterThan(size(card, width: width).height, 60)
    }
}
