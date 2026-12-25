import SwiftUI
import XCTest
@testable import Ledger

final class SettingsDisplayTests: XCTestCase {
    func testTheAppSwitchAndTheSystemSettingBothReduceMotion() {
        XCTAssertTrue(ReduceMotionSource.reduces(forced: nil, system: false, chosen: true))
        XCTAssertTrue(ReduceMotionSource.reduces(forced: nil, system: true, chosen: false))
        XCTAssertFalse(ReduceMotionSource.reduces(forced: nil, system: false, chosen: false))
        XCTAssertFalse(ReduceMotionSource.reduces(forced: false, system: true, chosen: true))
    }

    func testTextSizeHasAName() {
        XCTAssertEqual(TextSizeWords.name(.large), "Standard")
        XCTAssertEqual(TextSizeWords.name(.accessibility2), "Accessibility")
    }
}
