import XCTest
@testable import Ledger

final class TrackingPolicyTests: XCTestCase {
    func testAsksOnlyWhenUndecidedActiveAndConsentDone() {
        XCTAssertFalse(TrackingPolicy.shouldAsk(status: .notDetermined, appActive: true, consentStepDone: true))
    }

    func testWaitsWhileAppIsNotActive() {
        XCTAssertFalse(TrackingPolicy.shouldAsk(status: .notDetermined, appActive: false, consentStepDone: true))
    }

    func testWaitsForConsentStep() {
        XCTAssertFalse(TrackingPolicy.shouldAsk(status: .notDetermined, appActive: true, consentStepDone: false))
    }

    func testNeverAsksOnceDecided() {
        for status in [TrackingStatus.authorized, .denied, .restricted] {
            XCTAssertFalse(TrackingPolicy.shouldAsk(status: status, appActive: true, consentStepDone: true))
        }
    }
}
