import XCTest
import SwiftUI
@testable import Ledger

@MainActor
final class FigureSeparatorTests: XCTestCase {
    func testSeparatorsStayNarrowWhenDigitsAreTabular() {
        let font = MBFont.uiFont(.rowFigure, .large, family: .schibsted)
        func width(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: [.font: font]).width }
        XCTAssertLessThan(width(","), width("0") * 0.8)
        XCTAssertLessThan(width(":"), width("0") * 0.8)
        XCTAssertLessThan(width("."), width("0") * 0.8)
        XCTAssertLessThan(width(":"), width("0") * 0.8)
        XCTAssertEqual(width("1"), width("0"), accuracy: 0.5)
    }
}
