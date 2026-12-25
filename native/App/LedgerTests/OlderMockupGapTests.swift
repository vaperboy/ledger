import XCTest
@testable import Ledger

final class OlderMockupGapTests: XCTestCase {
    func testAnArchitectStyleIsYoursForGoldOrLocked() {
        XCTAssertEqual(ArchitectState.of(owned: true, gold: 90), .yours)
        XCTAssertEqual(ArchitectState.of(owned: false, gold: 90), .forGold(90))
        XCTAssertEqual(ArchitectState.of(owned: false, gold: nil), .locked)
        XCTAssertEqual(ArchitectState.locked.button("Neon front"), "Locked")
    }
}
