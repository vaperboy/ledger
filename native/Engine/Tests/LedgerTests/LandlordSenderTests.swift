import XCTest
import GameCore
@testable import Events
@testable import Simulation

final class LandlordSenderTests: XCTestCase {
    func testARentLetterWithNoRealLandlordComesFromTheCity() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let co = try XCTUnwrap(e.state.liveCompanies.first)
        XCTAssertEqual(StrategicDecisions.landlordName(e.state, co, e.data), "City of London")
    }
}
