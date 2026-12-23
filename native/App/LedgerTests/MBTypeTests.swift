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

    func testFontsFollowDynamicType() {
        for role in [MBTextRole.overline, .caption, .cardTitle, .screenTitle, .bigFigure] {
            for type in [DynamicTypeSize.large, .accessibility5] {
                XCTAssertEqual(MBFont.uiFont(role, type).pointSize, MBFont.scaledSize(role, type), accuracy: 0.5, "\(role) \(type)")
            }
            XCTAssertGreaterThan(MBFont.uiFont(role, .accessibility5).pointSize, MBFont.uiFont(role, .large).pointSize, "\(role)")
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
        let nothing = MBMoneyFormat.parts(-0.2 * gbp.rate, currency: gbp, signed: true, short: false)
        XCTAssertEqual(nothing.sign, "")
        XCTAssertEqual(nothing.digits, "0")
        XCTAssertEqual(nothing.spoken, "0 pounds")
    }
}
