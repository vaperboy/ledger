import XCTest
import SwiftUI
@testable import Ledger

final class MBTabFadeTests: XCTestCase {
    func testStopsAreOrderedAndInsideUnitRange() {
        let l = MBTabFade.locations(barTop: 760, originY: 0, height: 852)
        XCTAssertEqual(l.solid, (760 - MBTabFade.ramp) / 852, accuracy: 0.0001)
        XCTAssertEqual(l.clear, (760 + MBOrb.raise + MBTabBarMetrics.barHeight / 2) / 852, accuracy: 0.0001)
        XCTAssertLessThan(l.solid, l.clear)
    }

    func testClampsWhenBarIsOutsideFrame() {
        let l = MBTabFade.locations(barTop: 2000, originY: 0, height: 852)
        XCTAssertEqual(l.solid, 1)
        XCTAssertEqual(l.clear, 1)
        XCTAssertEqual(MBTabFade.locations(barTop: 760, originY: 0, height: 0).clear, 1)
    }
}
