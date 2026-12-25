import XCTest
@testable import Simulation

final class PassBeforeStartTests: XCTestCase {
    func testTheFirstPassShowsItsRewardsBeforeTheStartDay() throws {
        let start = try XCTUnwrap(SeasonCatalog.startDay(of: 1))
        for step in 1...SeasonPass.tierCount {
            XCTAssertNotNil(SeasonRewards.reward(.premium, tier: step, season: 1, today: start - 7), "step \(step)")
        }
        XCTAssertNotNil(SeasonRewards.reward(.free, tier: 1, season: 1, today: start - 7))
        XCTAssertNil(SeasonRewards.reward(.premium, tier: 1, season: 2, today: start - 7))
    }
}
