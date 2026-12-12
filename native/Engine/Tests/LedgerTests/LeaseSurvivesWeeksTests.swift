import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class LeaseSurvivesWeeksTests: XCTestCase {
    func testALeaseStaysAndChargesRentEveryWeekWithTheFullWorld() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 1, computerPlayers: .full)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 5_000_000, why: "Test funds")
            if case .success(let made) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = made }
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
            if let i = s.companyIndex(id) { _ = OpeningChecklist.open(&s, companyIndex: i, data: data) }
        }
        XCTAssertEqual(PremisesLease.leases(e.state, businessID: id).count, 1)
        for _ in 0..<(8 * 7) { e.nextDay() }
        let lease = try XCTUnwrap(PremisesLease.leases(e.state, businessID: id).first, "the lease is still held after eight weeks")
        let rent = e.state.company(id)?.activity.total["rent"] ?? 0
        XCTAssertGreaterThan(rent, lease.monthlyRent * 12 / 52 * 6)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }
}
