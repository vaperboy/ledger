import XCTest
@testable import Simulation
import Businesses
import GameCore

final class ShowcaseEmpireTests: XCTestCase {
    func testShowcaseEmpireMakesEveryPart() throws {
        var e = try GameEngine.showcase(days: 30)
        e.setShowcaseLevel(25)
        XCTAssertEqual(e.addShowcaseEmpire(), [])
        let cafe = try XCTUnwrap(e.state.companies.first { $0.type == "cafe" }?.id)
        XCTAssertEqual(e.volumeContracts(companyID: cafe).count, 1)
        XCTAssertNotNil(e.state.companies.first { $0.type == "cardealer" })
    }
}
