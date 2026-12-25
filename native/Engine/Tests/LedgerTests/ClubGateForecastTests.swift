import XCTest
import GameCore
import Businesses
import Simulation

final class ClubGateForecastTests: XCTestCase {
    func testHigherPricesMeanFewerSeatsSold() throws {
        var e = try SpecialTradesTests.engine("NO")
        guard case .ok(let id) = e.foundClub(countryCode: "NO", allowRetired: true) else { return XCTFail("no club") }
        let low = try XCTUnwrap(e.clubGate(companyID: id, level: -1))
        let normal = try XCTUnwrap(e.clubGate(companyID: id, level: 0))
        let high = try XCTUnwrap(e.clubGate(companyID: id, level: 1))
        XCTAssertGreaterThan(low.fill, normal.fill)
        XCTAssertGreaterThan(normal.fill, high.fill)
        XCTAssertGreaterThan(normal.money, 0)
    }

    func testTheForecastIsTheGateTheClubIsPaid() throws {
        var e = try SpecialTradesTests.engine("NO")
        guard case .ok(let id) = e.foundClub(countryCode: "NO", allowRetired: true) else { return XCTFail("no club") }
        for _ in 0..<60 {
            SpecialTradesTests.play(&e, days: 7)
            guard let c = e.clubSummary(companyID: id), let paid = c.weekly["match"], paid > 0 else { continue }
            let expected = try XCTUnwrap(e.clubGate(companyID: id, level: c.ticketLevel))
            XCTAssertEqual(expected.fill, c.fill, accuracy: 0.05)
            XCTAssertEqual(expected.money / paid, 1, accuracy: 0.1)
            return
        }
        XCTFail("no home match")
    }
}
