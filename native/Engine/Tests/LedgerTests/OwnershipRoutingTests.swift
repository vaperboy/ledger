import XCTest
@testable import Events
@testable import Businesses
import GameCore
import Countries
import Finance
import Simulation

final class OwnershipRoutingTests: XCTestCase {
    func testBuyBackTakesOneBoardSeatAway() throws {
        var e = try ScenarioTests.engine("UK")
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set("holders", .array([.object(["name": "Ann Owner", "pct": 30, "sat": 50])]))
            s.companies[i].ownership = 70
            s.companies[i].set("flags", .object(["boardSeat": 2]))
        }
        XCTAssertNotNil(e.buyBackPrice(companyID: id, holder: "Ann Owner"))
        XCTAssertTrue(e.buyBackStake(companyID: id, holder: "Ann Owner"))
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.value("flags")["boardSeat"].double, 1)
        XCTAssertEqual(co.ownership, 100, accuracy: 0.001)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testBigMeetingStakesAreOwnedByOneSystem() throws {
        var e = try ScenarioTests.engine("UK")
        e.update { s, _, _ in s.rest["stakes"] = .array([.object(["id": 1, "name": "X Group", "pct": 25, "val": 1000, "yld": 0.08])]) }
        XCTAssertEqual(e.bigMeetingStakes.count, 1)
        XCTAssertEqual(e.bigMeetingStakes.first?.name, "X Group")
    }

}
