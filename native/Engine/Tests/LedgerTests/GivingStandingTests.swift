import XCTest
import GameCore
import Businesses
@testable import Simulation

final class GivingStandingTests: XCTestCase {
    func testAGiftIsCountedAndATownThatKnowsTheNameAsksLess() throws {
        var e = try BuildTestSupport.engine()
        _ = ScenarioTests.start(&e, "cafe")
        let place = try XCTUnwrap(e.givingPlaces.first)
        XCTAssertEqual(e.givingGiven, 0)
        XCTAssertEqual(e.givingHireEase(place), 0)
        let cost = Giving.cost(of: "food", e.state, e.data)
        e.update { s, data, _ in
            s.cash = max(s.cash, cost * 2)
            Giving.give(&s, giftID: "food", countryCode: place.countryCode, cityID: place.cityID, data: data)
        }
        let after = try XCTUnwrap(e.givingPlaces.first { $0.key == place.key })
        XCTAssertEqual(e.givingGiven, cost)
        XCTAssertGreaterThan(e.givingHireEase(after), 0)
        XCTAssertLessThanOrEqual(e.givingHireEase(after), 0.06)
    }
}
