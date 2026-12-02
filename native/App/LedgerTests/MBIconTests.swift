import XCTest
import SwiftUI
import UIKit
@testable import Ledger

@MainActor
final class MBIconTests: XCTestCase {
    func testSymbolsExist() {
        for icon in MBIcon.allCases {
            guard let name = icon.symbol else { continue }
            XCTAssertNotNil(UIImage(systemName: name), "\(icon) uses a missing symbol \(name)")
        }
    }

    func testGlyphsParse() {
        for icon in MBIcon.allCases {
            guard let glyph = icon.glyph else { continue }
            let box = CGRect(origin: .zero, size: icon.viewBox).insetBy(dx: -0.5, dy: -0.5)
            let path = SVGPathData.parse(glyph)
            XCTAssertFalse(path.isEmpty, "\(icon) does not parse")
            XCTAssertTrue(box.contains(path.boundingRect), "\(icon) leaves its box")
        }
    }

    func testEveryCaseIsSymbolOrGlyph() {
        for icon in MBIcon.allCases {
            XCTAssertTrue((icon.symbol == nil) != (icon.glyph == nil), "\(icon)")
        }
    }

    func testLegacyGlyphMapping() {
        XCTAssertEqual(MBIcon(legacyGlyph: Glyph.edit), .edit)
        XCTAssertEqual(MBIcon(legacyGlyph: Glyph.lock), .lock)
        XCTAssertEqual(MBIcon(legacyGlyph: Glyph.shopBag), .store)
        XCTAssertNil(MBIcon(legacyGlyph: "M0 0"))
    }
}
