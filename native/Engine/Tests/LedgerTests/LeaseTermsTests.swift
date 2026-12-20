import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class LeaseTermsTests: XCTestCase {
    func testOneConversionTurnsMonthsIntoWeeksBothWays() {
        XCTAssertEqual(LeaseTerms.weekly(monthly: 5_200), 1_200, accuracy: 1e-9)
        XCTAssertEqual(LeaseTerms.monthly(weekly: LeaseTerms.weekly(monthly: 777)), 777, accuracy: 1e-9)
        XCTAssertEqual(LeaseTerms.weeks(months: 36), 156)
        XCTAssertEqual(LeaseTerms.weeks(months: 12), 52)
    }

    func testEquipmentAndVehicleLeasesAccrueTheSameWeeklyAmountForTheSameMonthlyPrice() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 11)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { return XCTFail("start") }
        func paid(equipment: Bool) -> Double {
            var copy = e
            var out = 0.0
            copy.update { s, d, _ in
                let i = s.companyIndex(id)!
                if equipment { s.setEquipmentLeaseMonthly(.object(["oven": .number(1_300)]), for: id) } else { s.setVehicles([.object(["mode": .string("lease"), "lease": .number(1_300)])], for: id) }
                let before = s.cash
                CompanyCosts.leaseInstalments(&s, companyIndex: i, data: d)
                out = before - s.cash
            }
            return out
        }
        XCTAssertGreaterThan(paid(equipment: true), 0)
        XCTAssertEqual(paid(equipment: true), paid(equipment: false), accuracy: 1e-9)
    }
}
