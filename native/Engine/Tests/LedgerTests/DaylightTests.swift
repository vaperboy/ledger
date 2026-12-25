import XCTest
import Countries
import Simulation

final class DaylightTests: XCTestCase {
    func testSunsetFollowsTheSeasonAndTheLatitude() throws {
        let winter = try XCTUnwrap(Daylight.sunsetHour(latitude: 51.5, dayOfYear: Daylight.dayOfYear(month: 11, day: 21)))
        let summer = try XCTUnwrap(Daylight.sunsetHour(latitude: 51.5, dayOfYear: Daylight.dayOfYear(month: 5, day: 21)))
        XCTAssertEqual(winter, 15.9, accuracy: 0.2)
        XCTAssertEqual(summer, 20.2, accuracy: 0.2)
        XCTAssertEqual(try XCTUnwrap(Daylight.sunsetHour(latitude: 0, dayOfYear: 100)), 18, accuracy: 0.05)
        XCTAssertNil(Daylight.sunsetHour(latitude: 80, dayOfYear: Daylight.dayOfYear(month: 5, day: 21)))
        XCTAssertEqual(Daylight.clock(15.9), "15:50")
    }

    func testTheGameSaysWhenTheSunSetsInYourCity() throws {
        for code in ["UK", "NO", "BR"] {
            let e = try GameEngine.newGame(countryCode: code, playerName: "T", seed: 1, story: .fresh)
            XCTAssertNotNil(e.sunsetTime(), code)
        }
    }
}
