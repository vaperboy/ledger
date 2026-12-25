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

    func testFeedbackDoesNotReadAsChat() throws {
        let name = try XCTUnwrap(MBIcon.feedback.symbol)
        XCTAssertFalse(name.contains("bubble") || name.contains("message"), name)
    }

    func testTheFirstAidKitIsOnlyUsedForHealth() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        for path in ["Features/Friends/PlayerProfileView.swift", "Features/Group/GroupBoards.swift", "Features/Group/GroupGoals.swift", "Features/Build/FactoryScreen.swift"] {
            let source = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            XCTAssertNil(source.range(of: #"\.cross\b"#, options: .regularExpression), path)
        }
        XCTAssertEqual(MBIcon.cross.symbol, "cross.case")
    }

    func testPathMapping() {
        XCTAssertEqual(MBIcon(path: MBGlyph.edit), .edit)
        XCTAssertEqual(MBIcon(path: MBGlyph.lock), .lock)
        XCTAssertEqual(MBIcon(path: MBGlyph.shopBag), .store)
        XCTAssertNil(MBIcon(path: "M0 0"))
    }
}
