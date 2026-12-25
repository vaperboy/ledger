import XCTest
import GameCore
import Countries
@testable import Businesses
@testable import Simulation

final class CampaignWeekCountTests: XCTestCase {
    func testTheCampaignCountsTheWeekItIsIn() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 7 * 6)
        let brief = Agencies.Brief(goal: .newCustomers, crowd: .offices, budget: try XCTUnwrap(e.agencyBudgets(companyID: id).last))
        let offer = e.agencyOffers(companyID: id, brief: brief)[2]
        XCTAssertEqual(offer.weeks, 2)
        e.launchCampaign(companyID: id, brief: brief, offer: offer)
        func campaign() throws -> Agencies.Campaign { try XCTUnwrap(e.agencyCampaign(companyID: id)) }
        XCTAssertTrue(try campaign().weeks.isEmpty)
        XCTAssertEqual(try campaign().weekNumber(week: e.state.week), 1)
        XCTAssertEqual(try campaign().length, 2)
        ScenarioTests.play(&e, days: 7)
        XCTAssertEqual(try campaign().weeks.count, 1)
        XCTAssertEqual(try campaign().weekNumber(week: e.state.week), 2, "the first numbers are in, so the second week is running")
        ScenarioTests.play(&e, days: 7)
        XCTAssertEqual(try campaign().weekNumber(week: e.state.week), 2, "never past the last week")
    }
}
