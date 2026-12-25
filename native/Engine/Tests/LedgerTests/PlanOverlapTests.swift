import XCTest
@testable import Simulation

final class PlanOverlapTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private var later: Date { now.addingTimeInterval(100) }

    func testBuyingPlusWhileHoldingPro() {
        XCTAssertEqual(PlanOverlap.buyingPlus(EntitlementSnapshot(owned: [.proYearly]), now: now), .plusOverProSubscription)
        XCTAssertEqual(PlanOverlap.buyingPlus(EntitlementSnapshot(owned: [.pro]), now: now), .plusOverProOwned)
        XCTAssertNil(PlanOverlap.buyingPlus(.free, now: now))
    }

    func testBuyingProWhileHoldingPlus() {
        XCTAssertEqual(PlanOverlap.buyingPro(EntitlementSnapshot(plusExpires: later), now: now), .proOverPlus)
        XCTAssertNil(PlanOverlap.buyingPro(.free, now: now))
        XCTAssertNil(PlanOverlap.buyingPro(EntitlementSnapshot(owned: [.pro], plusExpires: later), now: now))
    }

    func testHoldingBothGivesTheHigherPlanOnce() {
        let both = EntitlementSnapshot(owned: [.proYearly], plusExpires: later)
        XCTAssertTrue(both.isPlus(now: now))
        XCTAssertTrue(both.isAdFree(now: now))
        XCTAssertEqual(PlanPerk.perk(for: .pro)?.claimID(season: 1), PlanPerk.perk(for: .proYearly)?.claimID(season: 1))
        XCTAssertNil(PlanPerk.perk(for: .plusYearly))
    }
}
