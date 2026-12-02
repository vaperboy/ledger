import XCTest
import Observation
@testable import Ledger

@MainActor
final class QuietStoreTests: XCTestCase {
    func testAnUnchangedActionDoesNotPublish() async {
        let store = GameStore()
        _ = await store.newGame(name: "Quiet", countryCode: "UK")
        var fired = false
        withObservationTracking({ _ = store.engine }, onChange: { fired = true })
        store.act { _ in }
        XCTAssertFalse(fired)
        store.act { $0.markSeen() }
        XCTAssertTrue(fired)
    }

    func testSyncingPlayerCompaniesTwiceDoesNotPublish() async {
        let store = GameStore()
        _ = await store.newGame(name: "Quiet", countryCode: "UK")
        store.syncPlayerCompanies()
        var fired = false
        withObservationTracking({ _ = store.engine }, onChange: { fired = true })
        store.syncPlayerCompanies()
        XCTAssertFalse(fired)
    }
}
