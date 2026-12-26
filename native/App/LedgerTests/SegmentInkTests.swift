import SwiftUI
import XCTest
@testable import Ledger

@MainActor
final class SegmentInkTests: XCTestCase {
    func testTheChosenTabIsReadableOnEveryBackdrop() {
        XCTAssertFalse(LookTone.table.isEmpty)
        for id in LookTone.table.keys.sorted() {
            let look: PlayerLook = PlayerLook.forBackground(id: id)
            let inks = MBSegmentInks(player: look)
            let ground = TabTint(look.ground)
            let well = TabTint(inks.well, over: ground)
            let pill = TabTint(inks.pill, over: well)
            let chosen: Double = TabTint(inks.chosen, over: pill).contrast(pill)
            let rest: Double = TabTint(inks.rest, over: well).contrast(well)
            XCTAssertGreaterThanOrEqual(chosen, 4.5, "chosen tab on \(id) \(chosen)")
            XCTAssertGreaterThanOrEqual(rest, 4.5, "other tab on \(id) \(rest)")
        }
    }
}
