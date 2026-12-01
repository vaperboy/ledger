import XCTest
import Observation
@testable import Ledger

@MainActor
final class ObservationTrackingTests: XCTestCase {
    func testAToastDoesNotRedrawATabReader() {
        let store = GameStore()
        var fired = false
        withObservationTracking({ _ = store.tab }, onChange: { fired = true })
        store.tell("Saved", "Your settings are saved.")
        XCTAssertFalse(fired)
    }

    func testATabChangeDoesNotRedrawANoticeReader() {
        let store = GameStore()
        var fired = false
        withObservationTracking({ _ = store.events.toasts }, onChange: { fired = true })
        store.selectTab(.phone)
        XCTAssertFalse(fired)
        store.tell("Saved", "Your settings are saved.")
        XCTAssertTrue(fired)
    }
}
