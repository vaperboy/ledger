import XCTest
@testable import Ledger

final class BankHomeTests: XCTestCase {
    func testAPaymentNamesTheCompanyFirstAndTheReasonSecond() {
        let words = BankRecentLine.words(label: "Sales \u{00B7} Harbour Coffee", dateText: "2 Feb 2027")
        XCTAssertEqual(words.title, "Harbour Coffee")
        XCTAssertEqual(words.reason, "Sales")
        let plain = BankRecentLine.words(label: "Income tax", dateText: "2 Feb 2027")
        XCTAssertEqual(plain.title, "Income tax")
        XCTAssertEqual(plain.reason, "2 Feb 2027")
    }

    func testTheBalanceCurveRunsFromEdgeToEdge() {
        let points = BankCurveShape.points([1, 5, 3], size: CGSize(width: 390, height: 100))
        XCTAssertEqual(points.first?.x ?? -1, 0, accuracy: 0.5)
        XCTAssertEqual(points.last?.x ?? -1, 390, accuracy: 0.5)
        XCTAssertTrue(points.allSatisfy { $0.y >= 0 && $0.y <= 100 })
    }
}
