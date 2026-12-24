import XCTest
import GameCore
import Businesses
import Simulation

final class GivingTotalsTests: XCTestCase {
    func testGivenSoFarAddsGiftsRenewalsAndTheEndowment() throws {
        var e = try MoneyLoop.rich()
        XCTAssertEqual(e.givenSoFar, 0)
        let place = try XCTUnwrap(e.givingPlaces.first)
        let cost = e.giftCost("food")
        XCTAssertEqual(e.give(giftID: "food", countryCode: place.countryCode, cityID: place.cityID), .ok)
        XCTAssertEqual(e.givenSoFar, cost)
        XCTAssertEqual(e.startFoundation(amount: 1_000_000), .ok)
        XCTAssertEqual(e.givenSoFar, cost + 1_000_000)
        e.update { s, d, _ in
            s.week += 52
            Giving.weekly(&s, data: d)
        }
        XCTAssertGreaterThan(e.givenSoFar, cost + 1_000_000)
    }

    func testAnOldSaveWithoutATotalStartsAtTheEndowment() throws {
        var e = try MoneyLoop.rich()
        XCTAssertEqual(e.startFoundation(amount: 500_000), .ok)
        XCTAssertEqual(e.givenSoFar, 500_000)
    }

    func testTheYearlyGrantIsOneValue() {
        XCTAssertEqual(Giving.yearlyGrant(capital: 1_000_000), 1_000_000 * Giving.yearlyGrantShare)
        XCTAssertEqual(Giving.yearlyGrantShare, 0.04)
    }
}
