import XCTest
import SwiftUI
@testable import Ledger

@MainActor
final class MBStatesTests: XCTestCase {
    func testFortyDrawings() {
        XCTAssertEqual(MBIcon.emptyDrawings.count, 40)
        for icon in MBIcon.emptyDrawings {
            XCTAssertNotNil(icon.glyph, "\(icon)")
            XCTAssertEqual(icon.viewBox, CGSize(width: 120, height: 80), "\(icon)")
        }
    }

    func testSharedDrawingsAreIcons() {
        for icon in [MBIcon.emptyTray, .emptySearch, .brokenLink] {
            XCTAssertEqual(icon.viewBox, CGSize(width: 24, height: 24), "\(icon)")
        }
    }

    func testFirstSeen() {
        MBEmptySeen.reset()
        XCTAssertTrue(MBEmptySeen.isFirst(.emptyHome))
        MBEmptySeen.mark(.emptyHome)
        XCTAssertFalse(MBEmptySeen.isFirst(.emptyHome))
        XCTAssertFalse(MBEmptySeen.isFirst(.emptyTray))
    }
}
