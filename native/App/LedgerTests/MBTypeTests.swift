import XCTest
import SwiftUI
import Countries
@testable import Ledger

@MainActor
final class MBTypeTests: XCTestCase {
    func testFontRegistered() {
        XCTAssertNotNil(UIFont(name: MBFont.postScriptName, size: 12))
    }

    func testFiguresAreTabular() {
        for role in [MBTextRole.heroFigure, .cardFigure, .smallFigure] {
            let f = MBFont.uiFont(role, .large)
            let narrow = ("1111111" as NSString).size(withAttributes: [.font: f]).width
            let wide = ("8888888" as NSString).size(withAttributes: [.font: f]).width
            XCTAssertEqual(narrow, wide, accuracy: 0.5, "\(role)")
        }
    }

    func testMoneyParts() throws {
        let country = try XCTUnwrap(CountryBook.bundled().countries.first { $0.currencyCode == "GBP" })
        let gbp = Currency(country: country, rates: ExchangeRates())
        let p = MBMoneyFormat.parts(-717 * gbp.rate, currency: gbp, signed: true, short: false)
        XCTAssertEqual(p.sign, "\u{2212}")
        XCTAssertEqual(p.symbol, "£")
        XCTAssertEqual(p.digits, "717")
        XCTAssertEqual(p.spoken, "down 717 pounds")
    }
}
