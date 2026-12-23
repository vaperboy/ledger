import XCTest
import Simulation
@testable import Ledger

final class SkinEquipSummaryTests: XCTestCase {
    func testFreeItemsAlwaysOwned() {
        let s = SkinEquipSummary.make(SeasonPass(today: 0), level: 1, ownsPass: false)
        XCTAssertTrue(s.cards.first { $0.id == "card.gold" }?.owned == true)
        XCTAssertTrue(s.backgrounds.first { $0.id == "screen.default" }?.owned == true)
    }

    func testLockedLineForLevel() {
        let s = SkinEquipSummary.make(SeasonPass(today: 0), level: 12, ownsPass: false)
        let tile = s.cards.first { $0.id == "card.silver" }
        XCTAssertEqual(tile?.owned, false)
        XCTAssertEqual(tile?.unlockLine, "Reach level 20")
    }

    func testLevelRewardsAreOwnedOnceTheLevelIsReached() {
        let before = SkinEquipSummary.make(SeasonPass(today: 0), level: 13, ownsPass: false)
        XCTAssertEqual(before.backgrounds.first { $0.id == "screen.steelwarehouse" }?.owned, false)
        let after = SkinEquipSummary.make(SeasonPass(today: 0), level: 20, ownsPass: false)
        XCTAssertEqual(after.backgrounds.first { $0.id == "screen.steelwarehouse" }?.owned, true)
        XCTAssertEqual(after.cards.first { $0.id == "card.silver" }?.owned, true)
    }

    func testEquipChangesEquippedOnly() {
        var pass = SeasonPass(today: 0)
        pass.grantOwned("card.navy")
        _ = pass.equip("card.navy", replacing: true)
        let s = SkinEquipSummary.make(pass, level: 30, ownsPass: false)
        XCTAssertEqual(s.equippedCard, "card.navy")
        XCTAssertEqual(s.equippedBackground, "screen.default")
    }

    func testOrderOwnedFirst() {
        var pass = SeasonPass(today: 0)
        pass.grantOwned("card.navy")
        let s = SkinEquipSummary.make(pass, level: 1, ownsPass: false)
        let flags = s.cards.map(\.owned)
        let firstShut = flags.firstIndex(of: false) ?? flags.count
        XCTAssertFalse(flags[firstShut...].contains(true))
    }
}
