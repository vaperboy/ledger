import XCTest
@testable import Simulation

final class CityServicesMoneyTests: XCTestCase {
    func testServerMoneyRoundTrips() throws {
        let engine = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 1)
        XCTAssertGreaterThan(engine.cityServiceMoney(nok: 1000), 0)
        XCTAssertEqual(engine.cityServiceNOK(engine.cityServiceMoney(nok: 1800)), 1800)
    }
}
