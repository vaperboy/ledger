import XCTest
import SwiftUI
@testable import Ledger

final class MBTabFadeTests: XCTestCase {
    func testTheFadeStartsAboveTheBarAndEndsAtItsMiddle() {
        let strip = MBTabFade.strip(barTop: 760, originY: 47)
        XCTAssertEqual(strip.top, 760 - MBTabFade.ramp - 47, accuracy: 0.0001)
        XCTAssertEqual(strip.ramp, MBTabFade.ramp, accuracy: 0.0001)
        XCTAssertEqual(MBTabFade.clearPoint(barTop: 760), 760, accuracy: 0.0001)
    }

    func testOnlyTheStripUnderTheBarIsRedrawn() {
        let page = CGRect(x: 0, y: 0, width: 390, height: 763)
        let below: Path = MBBelow(top: 699).path(in: page)
        XCTAssertFalse(below.contains(CGPoint(x: 195, y: 400)))
        XCTAssertFalse(below.contains(CGPoint(x: 195, y: 698)))
        XCTAssertTrue(below.contains(CGPoint(x: 195, y: 700)))
        XCTAssertTrue(below.contains(CGPoint(x: 195, y: 830)))
    }
}
